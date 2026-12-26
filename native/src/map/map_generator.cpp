#include "map_generator.hpp"
#include "canvas_area.hpp"
#include "map_warp.hpp"
#include "street_planner.hpp"
#include "vegetation_planner.hpp"

#include <algorithm>
#include <array>
#include <cmath>

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

constexpr float ROAD_STEP = 8.0f;
constexpr float CUL_DE_SAC_ROOM = 10.5f;
constexpr float CREEK_HALF = 5.0f;

void MapGenerator::setRules(const godot::Dictionary& values)
{
    const godot::PackedFloat32Array widths = values.get("road_widths", godot::PackedFloat32Array());
    ERR_FAIL_COND_MSG(widths.size() != ROAD_COUNT, "road_widths needs one width per road rank.");
    for (int i = 0; i < ROAD_COUNT; ++i)
    {
        rules.roadWidths[i] = widths[i];
    }
    rules.snap = number(values, "snap");
    rules.snapDowntown = number(values, "snap_downtown");
    rules.culDeSac = number(values, "cul_de_sac");
    rules.warp = number(values, "warp");
    rules.alley = number(values, "alley");
    rules.downtownRadius = number(values, "downtown_radius");
    rules.midtownRadius = number(values, "midtown_radius");
    rules.industryOver = number(values, "industry_over");
    rules.commercialOver = number(values, "commercial_over");
    rules.ruralOver = number(values, "rural_over");
    rules.apartmentsOver = number(values, "apartments_over");
    rules.parkShare = number(values, "park_share");
    rules.schoolShare = number(values, "school_share");
    rules.creekTrees = number(values, "creek_trees");
    rules.siteTrees = number(values, "site_trees");
    rules.brushWild = number(values, "brush_wild");
    rules.brushTown = number(values, "brush_town");
}

void MapGenerator::setUseRule(int use, const godot::Dictionary& values)
{
    ERR_FAIL_INDEX(use, USE_COUNT);
    UseRule& rule = rules.uses[use];
    rule.blockMin = number(values, "block_min");
    rule.blockShortMax = number(values, "block_short_max");
    rule.blockLongMax = number(values, "block_long_max");
    rule.setback = number(values, "setback");
    rule.lotChance = number(values, "lot_chance");
    rule.innerChance = number(values, "inner_chance");
    rule.treeRate = number(values, "tree_rate");
    rule.concrete = number(values, "concrete");
    rule.lush = number(values, "lush");
}

void MapGenerator::setHabitat(int habitat, const godot::PackedInt32Array& models,
    const godot::PackedFloat32Array& weights)
{
    ERR_FAIL_INDEX(habitat, HABITAT_COUNT);
    habitats[static_cast<std::size_t>(habitat)] = toChoices(models, weights);
}

void MapGenerator::setCity(const godot::Rect2& rect)
{
    city = toRect(rect);
}

void MapGenerator::addSite(const godot::Vector2& anchor, int use)
{
    ERR_FAIL_INDEX(use, USE_COUNT);
    MapSite site;
    site.anchor = MapPoint{ anchor.x, anchor.y };
    site.use = use;
    streets.sites.push_back(site);
}

void MapGenerator::setDowntown(const godot::Vector2& center)
{
    streets.downtown = MapPoint{ center.x, center.y };
}

void MapGenerator::setRail(float z)
{
    streets.railZ = z;
}

void MapGenerator::setCreek(const godot::PackedVector2Array& points)
{
    streets.creek.clear();
    for (const godot::Vector2& point : points)
    {
        streets.creek.push_back(MapPoint{ point.x, point.y });
    }
}

void MapGenerator::plan(std::int64_t newSeed)
{
    seed = newSeed;
    streets.blocks.clear();
    streets.roads.clear();
    const std::vector<MapFootprint> footprints = canvas.footprints;
    canvas = MapCanvas();
    canvas.footprints = footprints;
    buildings = BuildingPlanner(static_cast<std::uint64_t>(seed));
    StreetPlanner planner(static_cast<std::uint64_t>(seed), city, rules);
    planner.build(streets);
    findJunctions();
    bendRoads();
}

void MapGenerator::survey(std::int64_t newSeed)
{
    seed = newSeed;
    buildings = BuildingPlanner(static_cast<std::uint64_t>(seed));
}

void MapGenerator::addSiteRect(const godot::Rect2& rect, int use)
{
    addSite(rect.get_center(), use);
    streets.sites.back().rect = toRect(rect);
}

void MapGenerator::setJunctions(const godot::PackedVector2Array& points)
{
    junctions.clear();
    for (const godot::Vector2& point : points)
    {
        junctions.push_back(MapPoint{ point.x, point.y });
    }
}

void MapGenerator::setUseGrid(const godot::Vector2& origin, float cell, int columns, const godot::PackedByteArray& uses)
{
    ERR_FAIL_COND(cell <= 0.0f || columns <= 0 || uses.size() % columns != 0);
    MapUseGrid& grid = streets.useGrid;
    grid.x = origin.x;
    grid.z = origin.y;
    grid.cell = cell;
    grid.columns = columns;
    grid.uses.clear();
    for (const std::uint8_t use : uses)
    {
        ERR_FAIL_COND(use >= USE_COUNT);
        grid.uses.push_back(use);
    }
}

void MapGenerator::addWater(const godot::PackedVector2Array& shore)
{
    ERR_FAIL_COND_MSG(shore.size() < 3, "Water needs three points.");
    std::vector<MapPoint> points;
    for (const godot::Vector2& point : shore)
    {
        points.push_back(MapPoint{ point.x, point.y });
    }
    streets.water.push_back(points);
}

void MapGenerator::setBuildings(int use, const godot::PackedInt32Array& models,
    const godot::PackedFloat32Array& weights)
{
    ERR_FAIL_INDEX(use, USE_COUNT);
    const MapChoices choices = toChoices(models, weights);
    ERR_FAIL_COND(!usable(choices));
    frontage[static_cast<std::size_t>(use)] = choices;
}

godot::PackedVector4Array MapGenerator::lineRoad(int road, float share, float depth)
{
    godot::PackedVector4Array out;
    ERR_FAIL_COND_V(!hasRoad(road), out);
    for (const MapPlacement& placed :
        buildings.lineRoad(canvas, streets.roads[static_cast<std::size_t>(road)], rules, frontage, share, depth))
    {
        out.push_back(godot::Vector4(placed.x, placed.z, placed.yaw, static_cast<float>(placed.model)));
    }
    return out;
}

godot::Vector2 MapGenerator::nearestRoad(const godot::Vector2& point) const
{
    godot::Vector2 best = point;
    float gap = 1.0e12f;
    for (const MapRoad& road : streets.roads)
    {
        for (std::size_t i = 0; i + 1 < road.points.size() && road.rank != ROAD_RAIL; ++i)
        {
            const godot::Vector2 from(road.points[i].x, road.points[i].z);
            const godot::Vector2 step = godot::Vector2(road.points[i + 1].x, road.points[i + 1].z) - from;
            const float size = std::max(static_cast<float>(step.length_squared()), 0.0001f);
            const float share = std::clamp(static_cast<float>((point - from).dot(step)) / size, 0.0f, 1.0f);
            const godot::Vector2 at = from + step * share;
            const float distance = static_cast<float>(at.distance_squared_to(point));
            if (distance < gap)
            {
                gap = distance;
                best = at;
            }
        }
    }
    return best;
}

godot::PackedFloat32Array MapGenerator::getWaterBoxes() const
{
    godot::PackedFloat32Array out;
    for (const float value : waterMap.findBoxes(canvas.grid, streets.water))
    {
        out.push_back(value);
    }
    return out;
}

godot::TypedArray<godot::Rect2> MapGenerator::getSiteRects() const
{
    godot::TypedArray<godot::Rect2> rects;
    for (const MapSite& site : streets.sites)
    {
        rects.push_back(godot::Rect2(site.rect.x0, site.rect.z0, site.rect.x1 - site.rect.x0,
            site.rect.z1 - site.rect.z0));
    }
    return rects;
}

int MapGenerator::getBlockCount() const
{
    return static_cast<int>(streets.blocks.size());
}

godot::Rect2 MapGenerator::getBlockRect(int block) const
{
    ERR_FAIL_COND_V(!hasBlock(block), godot::Rect2());
    const MapRect& rect = streets.blocks[static_cast<std::size_t>(block)].rect;
    return godot::Rect2(rect.x0, rect.z0, rect.x1 - rect.x0, rect.z1 - rect.z0);
}

int MapGenerator::getBlockUse(int block) const
{
    ERR_FAIL_COND_V(!hasBlock(block), USE_NONE);
    return streets.blocks[static_cast<std::size_t>(block)].use;
}

int MapGenerator::getBlockSite(int block) const
{
    ERR_FAIL_COND_V(!hasBlock(block), -1);
    return streets.blocks[static_cast<std::size_t>(block)].site;
}

int MapGenerator::getBlockEdge(int block, int edge) const
{
    ERR_FAIL_COND_V(!hasBlock(block), ROAD_LOCAL);
    ERR_FAIL_INDEX_V(edge, 4, ROAD_LOCAL);
    return streets.blocks[static_cast<std::size_t>(block)].edges[edge];
}

void MapGenerator::addRoad(const godot::PackedVector2Array& points, int rank, float width)
{
    ERR_FAIL_INDEX(rank, ROAD_COUNT);
    ERR_FAIL_COND_MSG(points.size() < 2, "A road needs two points.");
    MapRoad road;
    road.rank = rank;
    road.width = width;
    for (const godot::Vector2& point : points)
    {
        road.points.push_back(MapPoint{ point.x, point.y });
    }
    streets.roads.push_back(road);
}

int MapGenerator::getRoadCount() const
{
    return static_cast<int>(streets.roads.size());
}

godot::PackedVector2Array MapGenerator::getRoadPoints(int road) const
{
    godot::PackedVector2Array out;
    ERR_FAIL_COND_V(!hasRoad(road), out);
    for (const MapPoint& point : streets.roads[static_cast<std::size_t>(road)].points)
    {
        out.push_back(godot::Vector2(point.x, point.z));
    }
    return out;
}

int MapGenerator::getRoadRank(int road) const
{
    ERR_FAIL_COND_V(!hasRoad(road), ROAD_LOCAL);
    return streets.roads[static_cast<std::size_t>(road)].rank;
}

float MapGenerator::getRoadWidth(int road) const
{
    ERR_FAIL_COND_V(!hasRoad(road), 0.0f);
    return streets.roads[static_cast<std::size_t>(road)].width;
}

bool MapGenerator::isCulDeSac(int road) const
{
    ERR_FAIL_COND_V(!hasRoad(road), false);
    return streets.roads[static_cast<std::size_t>(road)].culDeSac;
}

godot::PackedVector2Array MapGenerator::getJunctions() const
{
    godot::PackedVector2Array out;
    for (const MapPoint& junction : junctions)
    {
        out.push_back(godot::Vector2(junction.x, junction.z));
    }
    return out;
}

godot::Vector3i MapGenerator::getRoadStats() const
{
    return roadStats;
}

void MapGenerator::setModelBounds(int model, const godot::AABB& bounds)
{
    ERR_FAIL_COND(model < 0);
    if (!hasModel(model))
    {
        canvas.footprints.resize(static_cast<std::size_t>(model) + 1);
    }
    MapFootprint& foot = canvas.footprints[static_cast<std::size_t>(model)];
    foot.sizeX = bounds.size.x;
    foot.sizeZ = bounds.size.z;
    foot.centerX = bounds.position.x + bounds.size.x * 0.5f;
    foot.centerZ = bounds.position.z + bounds.size.z * 0.5f;
}

void MapGenerator::reserve(const godot::Rect2& rect)
{
    canvas.grid.paintRect(toRect(rect), TAKEN_RESERVED);
}

void MapGenerator::close(const godot::Rect2& rect)
{
    canvas.grid.paintRect(toRect(rect), TAKEN_CLOSED);
}

void MapGenerator::paintGround()
{
    const MapWarp warp = makeWarp();
    canvas.ground.paintWild(makeNoise());
    for (const MapBlock& block : streets.blocks)
    {
        canvas.ground.paintBlock(block, warp, rules.uses[block.use]);
    }
    canvas.ground.paintUses(streets.useGrid, rules, makeNoise());
    canvas.ground.paintCreek(streets.creek);
    for (const std::vector<MapPoint>& shore : streets.water)
    {
        canvas.ground.paintWater(shore);
    }
    waterMap.paint(canvas.grid, streets.water);
    for (const MapPoint& point : streets.creek)
    {
        canvas.grid.paintDisc(point, CREEK_HALF, TAKEN_CREEK);
    }
    for (const MapRoad& road : streets.roads)
    {
        for (std::size_t i = 0; i + 1 < road.points.size(); ++i)
        {
            const MapPoint& from = road.points[i];
            const MapPoint& to = road.points[i + 1];
            MapBox box;
            box.center = MapPoint{ (from.x + to.x) * 0.5f, (from.z + to.z) * 0.5f };
            box.halfX = road.width * 0.5f;
            box.halfZ = std::hypot(to.x - from.x, to.z - from.z) * 0.5f;
            box.yaw = std::atan2(to.x - from.x, to.z - from.z);
            canvas.grid.paintBox(box, TAKEN_ROAD);
        }
        if (road.culDeSac)
        {
            canvas.grid.paintDisc(road.points.back(), CUL_DE_SAC_ROOM, TAKEN_ROAD);
        }
    }
}

void MapGenerator::paintConcrete(const godot::Vector2& center, const godot::Vector2& size, float yaw)
{
    MapBox box;
    box.center = MapPoint{ center.x, center.y };
    box.halfX = size.x * 0.5f;
    box.halfZ = size.y * 0.5f;
    box.yaw = yaw;
    canvas.ground.paintConcrete(box);
}

int MapGenerator::flagsAt(const godot::Vector2& point) const
{
    return canvas.grid.flagsAt(point.x, point.y);
}

bool MapGenerator::tryPlace(int model, const godot::Vector2& center, float yaw, float gap, int forbidden)
{
    ERR_FAIL_COND_V(!hasModel(model), false);
    const MapPlacer placer;
    return placer.place(canvas, model, MapPoint{ center.x, center.y }, yaw, gap,
        static_cast<std::uint8_t>(forbidden));
}

void MapGenerator::addModel(int model, const godot::Vector2& center, float yaw)
{
    ERR_FAIL_COND(!hasModel(model));
    const MapPlacer placer;
    placer.add(canvas, model, MapPoint{ center.x, center.y }, yaw, 1.0f);
}

godot::PackedVector4Array MapGenerator::lineEdge(int block, int edge, int use, const godot::PackedInt32Array& models,
    const godot::PackedFloat32Array& weights)
{
    godot::PackedVector4Array out;
    const MapChoices choices = toChoices(models, weights);
    ERR_FAIL_COND_V(!hasBlock(block) || !usable(choices), out);
    ERR_FAIL_INDEX_V(edge, 4, out);
    ERR_FAIL_INDEX_V(use, USE_COUNT, out);
    for (const MapPlacement& placed : buildings.lineEdge(canvas, streets.blocks[static_cast<std::size_t>(block)],
             makeWarp(), edge, rules.uses[use], rules.alley, choices))
    {
        out.push_back(godot::Vector4(placed.x, placed.z, placed.yaw, static_cast<float>(placed.model)));
    }
    return out;
}

void MapGenerator::fillBlock(int block, const godot::PackedInt32Array& models,
    const godot::PackedFloat32Array& weights)
{
    const MapChoices choices = toChoices(models, weights);
    ERR_FAIL_COND(!hasBlock(block) || !usable(choices));
    const MapBlock& target = streets.blocks[static_cast<std::size_t>(block)];
    buildings.fillInside(canvas, target, makeWarp(), rules.uses[target.use], rules.alley, choices);
}

void MapGenerator::plant()
{
    for (const MapChoices& habitat : habitats)
    {
        ERR_FAIL_COND_MSG(!usable(habitat), "Every habitat needs models: call set_habitat() first.");
    }
    VegetationPlanner vegetation(static_cast<std::uint64_t>(seed), makeNoise(), rules, habitats);
    vegetation.build(canvas, streets);
}

godot::PackedFloat32Array MapGenerator::getPlacements(int model) const
{
    godot::PackedFloat32Array out;
    for (const MapPlacement& placement : canvas.placements)
    {
        if (placement.model == model)
        {
            out.push_back(placement.x);
            out.push_back(placement.z);
            out.push_back(placement.yaw);
            out.push_back(placement.scale);
        }
    }
    return out;
}

godot::PackedByteArray MapGenerator::getGround() const
{
    const std::vector<std::uint8_t>& pixels = canvas.ground.getPixels();
    godot::PackedByteArray out;
    out.resize(static_cast<std::int64_t>(pixels.size()));
    std::copy(pixels.begin(), pixels.end(), out.ptrw());
    return out;
}

godot::Vector2i MapGenerator::getGroundSize() const
{
    return godot::Vector2i(GROUND_WIDTH, GROUND_HEIGHT);
}

godot::Rect2 MapGenerator::getGroundRect() const
{
    return godot::Rect2(CANVAS_ORIGIN_X, CANVAS_ORIGIN_Z, CANVAS_SIZE_X, CANVAS_SIZE_Z);
}

MapRect MapGenerator::toRect(const godot::Rect2& rect) const
{
    return MapRect{ rect.position.x, rect.position.y, rect.position.x + rect.size.x, rect.position.y + rect.size.y };
}

float MapGenerator::number(const godot::Dictionary& values, const char* key) const
{
    ERR_FAIL_COND_V_MSG(!values.has(key), 0.0f, godot::String("Missing map rule: ") + key);
    return static_cast<float>(static_cast<double>(values[key]));
}

MapChoices MapGenerator::toChoices(const godot::PackedInt32Array& models,
    const godot::PackedFloat32Array& weights) const
{
    MapChoices choices;
    ERR_FAIL_COND_V_MSG(models.size() != weights.size(), choices, "Each model needs one weight.");
    for (int i = 0; i < models.size(); ++i)
    {
        choices.models.push_back(models[i]);
        choices.weights.push_back(weights[i]);
    }
    return choices;
}

bool MapGenerator::usable(const MapChoices& choices) const
{
    for (const int model : choices.models)
    {
        if (!hasModel(model))
        {
            return false;
        }
    }
    return !choices.models.empty();
}

bool MapGenerator::hasBlock(int block) const
{
    return block >= 0 && block < static_cast<int>(streets.blocks.size());
}

bool MapGenerator::hasRoad(int road) const
{
    return road >= 0 && road < static_cast<int>(streets.roads.size());
}

bool MapGenerator::hasModel(int model) const
{
    return model >= 0 && model < static_cast<int>(canvas.footprints.size());
}

MapWarp MapGenerator::makeWarp() const
{
    return MapWarp(static_cast<std::uint32_t>(seed), city, streets, rules.warp);
}

MapNoise MapGenerator::makeNoise() const
{
    return MapNoise(static_cast<std::uint32_t>(seed) * 31u + 5u);
}

void MapGenerator::findJunctions()
{
    // 아직 휘지 않은 길은 모두 가로나 세로로 곧다.
    junctions.clear();
    roadStats = godot::Vector3i();
    for (const MapRoad& road : streets.roads)
    {
        if (road.culDeSac)
        {
            ++roadStats.x;
        }
    }
    for (const MapRoad& down : streets.roads)
    {
        const MapPoint& a = down.points.front();
        const MapPoint& b = down.points.back();
        if (a.x != b.x || down.rank == ROAD_RAIL)
        {
            continue;
        }
        for (const MapRoad& across : streets.roads)
        {
            const MapPoint& c = across.points.front();
            const MapPoint& d = across.points.back();
            const float slack = rules.roadWidths[ROAD_ARTERIAL] * 0.5f + 1.0f;
            if (c.z != d.z || across.rank == ROAD_RAIL || a.x < std::min(c.x, d.x) - slack
                || a.x > std::max(c.x, d.x) + slack || c.z < std::min(a.z, b.z) - slack
                || c.z > std::max(a.z, b.z) + slack)
            {
                continue;
            }
            const MapPoint at{ a.x, c.z };
            bool known = false;
            for (const MapPoint& other : junctions)
            {
                known = known || (std::abs(other.x - at.x) < 6.0f && std::abs(other.z - at.z) < 6.0f);
            }
            if (known)
            {
                // 반대편 길이 같은 자리에서 끝나면 네거리다.
                --roadStats.y;
                ++roadStats.z;
                continue;
            }
            const bool ends = std::abs(a.z - at.z) < slack || std::abs(b.z - at.z) < slack
                || std::abs(c.x - at.x) < slack || std::abs(d.x - at.x) < slack;
            if (ends)
            {
                ++roadStats.y;
            }
            else
            {
                ++roadStats.z;
            }
            junctions.push_back(at);
        }
    }
}

void MapGenerator::bendRoads()
{
    const MapWarp warp = makeWarp();
    for (MapRoad& road : streets.roads)
    {
        const MapPoint from = road.points.front();
        const MapPoint to = road.points.back();
        const int steps = std::max(1, static_cast<int>(std::hypot(to.x - from.x, to.z - from.z) / ROAD_STEP));
        road.points.clear();
        for (int i = 0; i <= steps; ++i)
        {
            const float t = static_cast<float>(i) / static_cast<float>(steps);
            road.points.push_back(warp.apply(MapPoint{ from.x + (to.x - from.x) * t, from.z + (to.z - from.z) * t }));
        }
    }
    for (MapPoint& junction : junctions)
    {
        junction = warp.apply(junction);
    }
}

void MapGenerator::_bind_methods()
{
    using godot::ClassDB;
    using godot::D_METHOD;
    ClassDB::bind_method(D_METHOD("set_rules", "rules"), &MapGenerator::setRules);
    ClassDB::bind_method(D_METHOD("set_use_rule", "use", "rule"), &MapGenerator::setUseRule);
    ClassDB::bind_method(D_METHOD("set_habitat", "habitat", "models", "weights"), &MapGenerator::setHabitat);
    ClassDB::bind_method(D_METHOD("set_city", "rect"), &MapGenerator::setCity);
    ClassDB::bind_method(D_METHOD("add_site", "anchor", "use"), &MapGenerator::addSite);
    ClassDB::bind_method(D_METHOD("set_downtown", "center"), &MapGenerator::setDowntown);
    ClassDB::bind_method(D_METHOD("set_rail", "z"), &MapGenerator::setRail);
    ClassDB::bind_method(D_METHOD("set_creek", "points"), &MapGenerator::setCreek);
    ClassDB::bind_method(D_METHOD("plan", "seed"), &MapGenerator::plan);
    ClassDB::bind_method(D_METHOD("survey", "seed"), &MapGenerator::survey);
    ClassDB::bind_method(D_METHOD("add_site_rect", "rect", "use"), &MapGenerator::addSiteRect);
    ClassDB::bind_method(D_METHOD("set_junctions", "points"), &MapGenerator::setJunctions);
    ClassDB::bind_method(D_METHOD("set_use_grid", "origin", "cell", "columns", "uses"), &MapGenerator::setUseGrid);
    ClassDB::bind_method(D_METHOD("add_water", "shore"), &MapGenerator::addWater);
    ClassDB::bind_method(D_METHOD("set_buildings", "use", "models", "weights"), &MapGenerator::setBuildings);
    ClassDB::bind_method(D_METHOD("line_road", "road", "share", "depth"), &MapGenerator::lineRoad);
    ClassDB::bind_method(D_METHOD("nearest_road", "point"), &MapGenerator::nearestRoad);
    ClassDB::bind_method(D_METHOD("get_water_boxes"), &MapGenerator::getWaterBoxes);
    ClassDB::bind_method(D_METHOD("get_site_rects"), &MapGenerator::getSiteRects);
    ClassDB::bind_method(D_METHOD("get_block_count"), &MapGenerator::getBlockCount);
    ClassDB::bind_method(D_METHOD("get_block_rect", "block"), &MapGenerator::getBlockRect);
    ClassDB::bind_method(D_METHOD("get_block_use", "block"), &MapGenerator::getBlockUse);
    ClassDB::bind_method(D_METHOD("get_block_site", "block"), &MapGenerator::getBlockSite);
    ClassDB::bind_method(D_METHOD("get_block_edge", "block", "edge"), &MapGenerator::getBlockEdge);
    ClassDB::bind_method(D_METHOD("add_road", "points", "rank", "width"), &MapGenerator::addRoad);
    ClassDB::bind_method(D_METHOD("get_road_count"), &MapGenerator::getRoadCount);
    ClassDB::bind_method(D_METHOD("get_road_points", "road"), &MapGenerator::getRoadPoints);
    ClassDB::bind_method(D_METHOD("get_road_rank", "road"), &MapGenerator::getRoadRank);
    ClassDB::bind_method(D_METHOD("get_road_width", "road"), &MapGenerator::getRoadWidth);
    ClassDB::bind_method(D_METHOD("is_cul_de_sac", "road"), &MapGenerator::isCulDeSac);
    ClassDB::bind_method(D_METHOD("get_junctions"), &MapGenerator::getJunctions);
    ClassDB::bind_method(D_METHOD("get_road_stats"), &MapGenerator::getRoadStats);
    ClassDB::bind_method(D_METHOD("set_model_bounds", "model", "bounds"), &MapGenerator::setModelBounds);
    ClassDB::bind_method(D_METHOD("reserve", "rect"), &MapGenerator::reserve);
    ClassDB::bind_method(D_METHOD("close", "rect"), &MapGenerator::close);
    ClassDB::bind_method(D_METHOD("paint_ground"), &MapGenerator::paintGround);
    ClassDB::bind_method(D_METHOD("paint_concrete", "center", "size", "yaw"), &MapGenerator::paintConcrete);
    ClassDB::bind_method(D_METHOD("flags_at", "point"), &MapGenerator::flagsAt);
    ClassDB::bind_method(D_METHOD("try_place", "model", "center", "yaw", "gap", "forbidden"), &MapGenerator::tryPlace);
    ClassDB::bind_method(D_METHOD("add_model", "model", "center", "yaw"), &MapGenerator::addModel);
    ClassDB::bind_method(D_METHOD("line_edge", "block", "edge", "use", "models", "weights"), &MapGenerator::lineEdge);
    ClassDB::bind_method(D_METHOD("fill_block", "block", "models", "weights"), &MapGenerator::fillBlock);
    ClassDB::bind_method(D_METHOD("plant"), &MapGenerator::plant);
    ClassDB::bind_method(D_METHOD("get_placements", "model"), &MapGenerator::getPlacements);
    ClassDB::bind_method(D_METHOD("get_ground"), &MapGenerator::getGround);
    ClassDB::bind_method(D_METHOD("get_ground_size"), &MapGenerator::getGroundSize);
    ClassDB::bind_method(D_METHOD("get_ground_rect"), &MapGenerator::getGroundRect);

    const godot::StringName owner = get_class_static();
    const std::array<std::pair<const char*, int>, 26> constants = { {
        { "USE_NONE", USE_NONE },
        { "USE_HOUSES", USE_HOUSES },
        { "USE_APARTMENTS", USE_APARTMENTS },
        { "USE_COMMERCIAL", USE_COMMERCIAL },
        { "USE_DOWNTOWN", USE_DOWNTOWN },
        { "USE_INDUSTRY", USE_INDUSTRY },
        { "USE_SCHOOL", USE_SCHOOL },
        { "USE_PARK", USE_PARK },
        { "USE_RURAL", USE_RURAL },
        { "ROAD_LOCAL", ROAD_LOCAL },
        { "ROAD_COLLECTOR", ROAD_COLLECTOR },
        { "ROAD_ARTERIAL", ROAD_ARTERIAL },
        { "ROAD_RAIL", ROAD_RAIL },
        { "HABITAT_WEST", HABITAT_WEST },
        { "HABITAT_EAST", HABITAT_EAST },
        { "HABITAT_CREEK", HABITAT_CREEK },
        { "HABITAT_TOWN", HABITAT_TOWN },
        { "HABITAT_BRUSH", HABITAT_BRUSH },
        { "HABITAT_BRUSH_WET", HABITAT_BRUSH_WET },
        { "HABITAT_GRASS", HABITAT_GRASS },
        { "TAKEN_ROAD", TAKEN_ROAD },
        { "TAKEN_SOLID", TAKEN_SOLID },
        { "TAKEN_RESERVED", TAKEN_RESERVED },
        { "TAKEN_CREEK", TAKEN_CREEK },
        { "TAKEN_CLOSED", TAKEN_CLOSED },
        { "TAKEN_ANY", TAKEN_ANY },
    } };
    for (const std::pair<const char*, int>& constant : constants)
    {
        ClassDB::bind_integer_constant(owner, godot::StringName(), constant.first, constant.second);
    }
}
