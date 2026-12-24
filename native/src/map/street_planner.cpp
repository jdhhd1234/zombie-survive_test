#include "street_planner.hpp"

#include <algorithm>
#include <cmath>

constexpr float SITE_HALF = 50.0f; // 구역 중심에서 길까지 적어도 이만큼 둔다
constexpr float SITE_MAX = 132.0f; // 구역 블록이 이보다 크면 더 자른다
constexpr float SITE_REST = 48.0f; // 구역을 잘라 내고 남는 블록의 최소 폭
constexpr float ZONE_MAX = 112.0f; // 구역 테두리의 최대 크기
constexpr float CUL_DE_SAC_MIN = 78.0f;
constexpr float CUL_DE_SAC_MAX = 200.0f;
constexpr int CUT_TRIES = 40;

StreetPlanner::StreetPlanner(std::uint64_t seed, const MapRect& city, const MapRules& rules)
    : random(seed), noise(static_cast<std::uint32_t>(seed) + 77u), city(city), rules(rules)
{
}

void StreetPlanner::build(MapPlan& plan)
{
    // 도시를 두르는 길
    addRoad(plan, MapPoint{ city.x0, city.z0 }, MapPoint{ city.x1, city.z0 }, ROAD_COLLECTOR);
    addRoad(plan, MapPoint{ city.x1, city.z0 }, MapPoint{ city.x1, city.z1 }, ROAD_COLLECTOR);
    addRoad(plan, MapPoint{ city.x0, city.z1 }, MapPoint{ city.x1, city.z1 }, ROAD_COLLECTOR);
    addRoad(plan, MapPoint{ city.x0, city.z0 }, MapPoint{ city.x0, city.z1 }, ROAD_COLLECTOR);
    MapBlock whole;
    const float edge = rules.roadWidths[ROAD_COLLECTOR] * 0.5f;
    whole.rect = MapRect{ city.x0 + edge, city.z0 + edge, city.x1 - edge, city.z1 - edge };
    for (int& rank : whole.edges)
    {
        rank = ROAD_COLLECTOR;
    }

    MapBlock north;
    MapBlock south;
    cut(plan, whole, false, 0.0f, ROAD_ARTERIAL, north, south);
    MapBlock far;
    MapBlock near;
    if (plan.railZ < 0.0f)
    {
        cut(plan, north, false, plan.railZ, ROAD_RAIL, far, near);
        splitArterials(plan, south);
    }
    else
    {
        cut(plan, south, false, plan.railZ, ROAD_RAIL, near, far);
        splitArterials(plan, north);
    }
    splitArterials(plan, near);
    splitArterials(plan, far);
}

void StreetPlanner::splitArterials(MapPlan& plan, const MapBlock& half)
{
    if (half.rect.x1 - half.rect.x0 < 780.0f)
    {
        split(plan, half, 0);
        return;
    }
    for (int i = 0; i < CUT_TRIES * 4; ++i)
    {
        float at = random.range(half.rect.x0 + 300.0f, half.rect.x1 - 300.0f);
        // 반대편에 난 큰길이 있으면 이어서 네거리로 만든다.
        for (const MapRoad& road : plan.roads)
        {
            const bool vertical = road.points.front().x == road.points.back().x;
            if (vertical && road.rank == ROAD_ARTERIAL && std::abs(road.points.front().x - at) < 170.0f)
            {
                at = road.points.front().x;
            }
        }
        if (at - half.rect.x0 > 200.0f && half.rect.x1 - at > 200.0f
            && clearOfSites(plan, half.rect, true, at, rules.roadWidths[ROAD_ARTERIAL]))
        {
            MapBlock west;
            MapBlock east;
            cut(plan, half, true, at, ROAD_ARTERIAL, west, east);
            splitArterials(plan, west);
            splitArterials(plan, east);
            return;
        }
    }
    split(plan, half, 0);
}

void StreetPlanner::split(MapPlan& plan, const MapBlock& block, int depth)
{
    const float sizeX = block.rect.x1 - block.rect.x0;
    const float sizeZ = block.rect.z1 - block.rect.z0;
    const int use = useAt(plan, block.rect);
    float least = rules.uses[use].blockMin;
    float shortMax = rules.uses[use].blockShortMax;
    float longMax = rules.uses[use].blockLongMax;
    if (siteIn(plan, block.rect) >= 0)
    {
        least = SITE_REST;
        shortMax = SITE_MAX;
        longMax = SITE_MAX;
    }
    bool vertical = sizeX >= sizeZ;
    const bool roomy = use == USE_HOUSES && siteIn(plan, block.rect) < 0 && std::min(sizeX, sizeZ) >= CUL_DE_SAC_MIN
        && std::max(sizeX, sizeZ) <= CUL_DE_SAC_MAX;
    const bool small = std::max(sizeX, sizeZ) <= longMax && std::min(sizeX, sizeZ) <= shortMax;
    if (small || (roomy && random.chance(rules.culDeSac)))
    {
        finishBlock(plan, block);
        return;
    }
    if (std::max(sizeX, sizeZ) <= longMax)
    {
        vertical = !vertical;
    }
    int rank = ROAD_LOCAL;
    if (depth < 2 && sizeX * sizeZ > 45000.0f)
    {
        rank = ROAD_COLLECTOR;
    }
    const bool downtown = use == USE_DOWNTOWN;
    for (int axis = 0; axis < 2; ++axis)
    {
        float at = 0.0f;
        if (findCut(plan, block, vertical, least, rules.roadWidths[rank], downtown, at))
        {
            MapBlock first;
            MapBlock second;
            cut(plan, block, vertical, at, rank, first, second);
            split(plan, first, depth + 1);
            split(plan, second, depth + 1);
            return;
        }
        vertical = !vertical;
    }
    finishBlock(plan, block);
}

void StreetPlanner::finishBlock(MapPlan& plan, MapBlock block)
{
    block.use = useAt(plan, block.rect);
    block.site = siteIn(plan, block.rect);
    if (block.site >= 0)
    {
        MapSite& site = plan.sites[static_cast<std::size_t>(block.site)];
        block.use = site.use;
        const float halfX = std::min(ZONE_MAX, block.rect.x1 - block.rect.x0) * 0.5f;
        const float halfZ = std::min(ZONE_MAX, block.rect.z1 - block.rect.z0) * 0.5f;
        const float x = std::clamp(site.anchor.x, block.rect.x0 + halfX, block.rect.x1 - halfX);
        const float z = std::clamp(site.anchor.z, block.rect.z0 + halfZ, block.rect.z1 - halfZ);
        site.rect = MapRect{ x - halfX, z - halfZ, x + halfX, z + halfZ };
    }
    else if (block.use == USE_HOUSES)
    {
        const float pick = random.uniform();
        if (pick < rules.parkShare)
        {
            block.use = USE_PARK;
        }
        else if (pick < rules.parkShare + rules.schoolShare)
        {
            block.use = USE_SCHOOL;
        }
        else
        {
            addCulDeSac(plan, block);
        }
    }
    plan.blocks.push_back(block);
}

void StreetPlanner::addCulDeSac(MapPlan& plan, const MapBlock& block)
{
    const float sizeX = block.rect.x1 - block.rect.x0;
    const float sizeZ = block.rect.z1 - block.rect.z0;
    if (std::min(sizeX, sizeZ) < CUL_DE_SAC_MIN)
    {
        return;
    }
    // 긴 변 가운데에서 안쪽으로 들어간다.
    const float along = random.range(0.42f, 0.58f);
    const float reach = random.range(0.5f, 0.62f);
    MapPoint from;
    MapPoint to;
    if (sizeX >= sizeZ)
    {
        from = MapPoint{ block.rect.x0 + sizeX * along, block.rect.z0 };
        to = MapPoint{ from.x, block.rect.z0 + sizeZ * reach };
        if (random.chance(0.5f))
        {
            from.z = block.rect.z1;
            to.z = block.rect.z1 - sizeZ * reach;
        }
    }
    else
    {
        from = MapPoint{ block.rect.x0, block.rect.z0 + sizeZ * along };
        to = MapPoint{ block.rect.x0 + sizeX * reach, from.z };
        if (random.chance(0.5f))
        {
            from.x = block.rect.x1;
            to.x = block.rect.x1 - sizeX * reach;
        }
    }
    addRoad(plan, from, to, ROAD_LOCAL);
    plan.roads.back().culDeSac = true;
}

void StreetPlanner::addRoad(MapPlan& plan, MapPoint from, MapPoint to, int rank)
{
    MapRoad road;
    road.points = { from, to };
    road.rank = rank;
    road.width = rules.roadWidths[rank];
    plan.roads.push_back(road);
}

void StreetPlanner::cut(MapPlan& plan, const MapBlock& block, bool vertical, float at, int rank, MapBlock& first,
    MapBlock& second)
{
    const float half = rules.roadWidths[rank] * 0.5f;
    first = block;
    second = block;
    if (vertical)
    {
        first.rect.x1 = at - half;
        second.rect.x0 = at + half;
        first.edges[1] = rank;
        second.edges[3] = rank;
        addRoad(plan, MapPoint{ at, block.rect.z0 - rules.roadWidths[block.edges[0]] * 0.5f },
            MapPoint{ at, block.rect.z1 + rules.roadWidths[block.edges[2]] * 0.5f }, rank);
        cutsX.push_back(at);
    }
    else
    {
        first.rect.z1 = at - half;
        second.rect.z0 = at + half;
        first.edges[2] = rank;
        second.edges[0] = rank;
        addRoad(plan, MapPoint{ block.rect.x0 - rules.roadWidths[block.edges[3]] * 0.5f, at },
            MapPoint{ block.rect.x1 + rules.roadWidths[block.edges[1]] * 0.5f, at }, rank);
        cutsZ.push_back(at);
    }
}

bool StreetPlanner::findCut(const MapPlan& plan, const MapBlock& block, bool vertical, float least, float width,
    bool downtown, float& at)
{
    float low = block.rect.z0;
    float high = block.rect.z1;
    if (vertical)
    {
        low = block.rect.x0;
        high = block.rect.x1;
    }
    low += least + width * 0.5f;
    high -= least + width * 0.5f;
    if (low > high)
    {
        return false;
    }
    float snapChance = rules.snap;
    if (downtown)
    {
        snapChance = rules.snapDowntown;
    }
    if (random.chance(snapChance))
    {
        const std::vector<float>* cuts = &cutsZ;
        if (vertical)
        {
            cuts = &cutsX;
        }
        for (const float used : *cuts)
        {
            if (used >= low && used <= high && clearOfSites(plan, block.rect, vertical, used, width))
            {
                at = used;
                return true;
            }
        }
    }
    const int site = siteIn(plan, block.rect);
    for (int i = 0; i < CUT_TRIES; ++i)
    {
        at = random.range(low, high);
        if (site >= 0 && i < CUT_TRIES / 2)
        {
            // 구역 바로 옆을 잘라 구역 블록을 알맞은 크기로 떼어 낸다.
            const MapPoint& anchor = plan.sites[static_cast<std::size_t>(site)].anchor;
            float middle = anchor.z;
            if (vertical)
            {
                middle = anchor.x;
            }
            float side = 1.0f;
            if (random.chance(0.5f))
            {
                side = -1.0f;
            }
            at = middle + side * (SITE_HALF + width * 0.5f + random.range(1.0f, 8.0f));
        }
        if (at >= low && at <= high && clearOfSites(plan, block.rect, vertical, at, width))
        {
            return true;
        }
    }
    return false;
}

bool StreetPlanner::contains(const MapRect& rect, const MapPoint& point) const
{
    return point.x >= rect.x0 && point.x <= rect.x1 && point.z >= rect.z0 && point.z <= rect.z1;
}

bool StreetPlanner::clearOfSites(const MapPlan& plan, const MapRect& rect, bool vertical, float at, float width) const
{
    for (const MapSite& site : plan.sites)
    {
        float gap = std::abs(site.anchor.z - at);
        if (vertical)
        {
            gap = std::abs(site.anchor.x - at);
        }
        if (contains(rect, site.anchor) && gap < SITE_HALF + width * 0.5f)
        {
            return false;
        }
    }
    return true;
}

int StreetPlanner::useAt(const MapPlan& plan, const MapRect& rect) const
{
    const float x = (rect.x0 + rect.x1) * 0.5f;
    const float z = (rect.z0 + rect.z1) * 0.5f;
    const float toDowntown = std::hypot(x - plan.downtown.x, z - plan.downtown.z);
    const float mix = noise.smooth(x, z, 170.0f);
    if (toDowntown < rules.downtownRadius)
    {
        return USE_DOWNTOWN;
    }
    const float toRail = std::min(std::abs(rect.z0 - plan.railZ), std::abs(rect.z1 - plan.railZ));
    if (toRail < 25.0f && mix > rules.industryOver)
    {
        return USE_INDUSTRY;
    }
    if (toDowntown < rules.midtownRadius)
    {
        if (mix > rules.commercialOver)
        {
            return USE_COMMERCIAL;
        }
        return USE_APARTMENTS;
    }
    // 도시 끝으로 갈수록 농지가 섞인다. 기지 쪽 입구는 비워 두지 않는다.
    const float toEdge = std::min({ city.x1 - x, z - city.z0, city.z1 - z });
    if (toEdge < 130.0f && noise.smooth(x + 500.0f, z, 240.0f) > rules.ruralOver)
    {
        return USE_RURAL;
    }
    if (mix > rules.apartmentsOver)
    {
        return USE_APARTMENTS;
    }
    return USE_HOUSES;
}

int StreetPlanner::siteIn(const MapPlan& plan, const MapRect& rect) const
{
    for (std::size_t i = 0; i < plan.sites.size(); ++i)
    {
        if (contains(rect, plan.sites[i].anchor))
        {
            return static_cast<int>(i);
        }
    }
    return -1;
}
