#include "nav_world.hpp"

#include <algorithm>
#include <cmath>
#include <functional>
#include <queue>
#include <utility>

constexpr int COVER_COLUMNS = static_cast<int>(NAV_WIDTH * NAV_CELL / COVER_BUCKET);
constexpr int COVER_ROWS = static_cast<int>(NAV_HEIGHT * NAV_CELL / COVER_BUCKET);
constexpr float BLOCKED_COST = 12.0f; // 막힌 칸도 지날 수는 있게 해서 벽에 붙은 유닛이 갇히지 않게 한다
constexpr int SEARCH_LIMIT = 400000;
// 먼 목표는 목표 쪽 칸을 먼저 뒤져 최단이 아니어도 빨리 찾는다.
constexpr float FAR_CELLS = 120.0f;
constexpr float FAR_GREED = 1.5f;
constexpr std::size_t ROUTE_MEMORY = 8;
constexpr float ROUTE_MIN_LENGTH = 100.0f; // 이보다 가까운 길은 기억하지 않고 매번 찾는다
constexpr float ROUTE_REUSE = 20.0f;       // 출발지와 목적지가 모두 이만큼 가까우면 길을 다시 쓴다
constexpr float DIAGONAL = 1.4142f;
constexpr std::size_t SMOOTH_REACH = 32;
constexpr int PUSH_PASSES = 4;

void NavWorld::clear()
{
    obstacles.clear();
    std::fill(blocked.begin(), blocked.end(), std::uint8_t{ 0 });
    for (std::vector<int>& list : cellObstacles)
    {
        list.clear();
    }
    cover.clear();
    coverBuckets.clear();
    routes.clear();
    nextRoute = 0;
    ++revision;
}

int NavWorld::addObstacle(float x, float z, float sizeX, float sizeZ, float yaw, bool isCover, float height)
{
    NavObstacle box = makeBox(x, z, sizeX, sizeZ, yaw);
    box.height = height;
    obstacles.push_back(box);
    const int index = static_cast<int>(obstacles.size()) - 1;
    rasterize(index);
    ++revision;
    hideCoveredPoints(box);
    if (isCover)
    {
        addCoverEdges(box);
    }
    return index;
}

void NavWorld::removeObstacle(int index)
{
    if (index < 0 || index >= getObstacleCount() || obstacles[static_cast<std::size_t>(index)].gone)
    {
        return;
    }
    NavObstacle& box = obstacles[static_cast<std::size_t>(index)];
    std::vector<int> cells;
    coveredCells(box, cells);
    for (const int cell : cells)
    {
        std::vector<int>& list = cellObstacles[static_cast<std::size_t>(cell)];
        list.erase(std::remove(list.begin(), list.end(), index), list.end());
        // 옆 장애물이 아직 걸쳐 있으면 계속 막힌 칸이다.
        blocked[static_cast<std::size_t>(cell)] = 0;
        for (const int other : list)
        {
            if (obstacles[static_cast<std::size_t>(other)].blocksPath)
            {
                blocked[static_cast<std::size_t>(cell)] = 1;
            }
        }
    }
    box.gone = true;
    std::vector<int> near;
    coverNear(box.x, box.z, std::hypot(box.halfX, box.halfZ) + COVER_OFFSET * 2.0f, near);
    for (const int point : near)
    {
        CoverPoint& spot = cover[static_cast<std::size_t>(point)];
        if (inside(box, spot.x, spot.z, COVER_OFFSET * 1.5f))
        {
            spot.valid = false;
        }
    }
    routes.clear();
    nextRoute = 0;
    ++revision;
}

float NavWorld::heightAt(float x, float z) const
{
    const int cell = cellOf(x, z);
    float height = 0.0f;
    if (cell < 0)
    {
        return height;
    }
    for (const int index : cellObstacles[static_cast<std::size_t>(cell)])
    {
        height = std::max(height, obstacles[static_cast<std::size_t>(index)].height);
    }
    return height;
}

void NavWorld::addPost(float x, float z, float width)
{
    // 길찾기가 기둥을 모르므로 유닛이 정면으로 걸어온다. 네모면 면에 걸려 멈추고, 둥글면 옆으로 흘러 지나간다.
    NavObstacle post = makeBox(x, z, 0.0f, 0.0f, 0.0f);
    post.round = width * 0.5f;
    post.blocksPath = false;
    obstacles.push_back(post);
    rasterize(static_cast<int>(obstacles.size()) - 1);
}

NavObstacle NavWorld::makeBox(float x, float z, float sizeX, float sizeZ, float yaw) const
{
    NavObstacle box;
    box.x = x;
    box.z = z;
    box.halfX = sizeX * 0.5f;
    box.halfZ = sizeZ * 0.5f;
    box.cosA = std::cos(yaw);
    box.sinA = std::sin(yaw);
    return box;
}

int NavWorld::getObstacleCount() const
{
    return static_cast<int>(obstacles.size());
}

bool NavWorld::isBlocked(float x, float z) const
{
    const int cell = cellOf(x, z);
    return cell >= 0 && blocked[static_cast<std::size_t>(cell)] != 0;
}

bool NavWorld::isCellBlocked(int cell) const
{
    return blocked[static_cast<std::size_t>(cell)] != 0;
}

std::uint32_t NavWorld::getRevision() const
{
    return revision;
}

bool NavWorld::lineClear(float ax, float az, float bx, float bz) const
{
    const int first = cellOf(ax, az);
    const int last = cellOf(bx, bz);
    const float dx = bx - ax;
    const float dz = bz - az;
    const float length = std::sqrt(dx * dx + dz * dz);
    const int steps = static_cast<int>(length / (NAV_CELL * 0.5f)) + 1;
    for (int s = 1; s < steps; ++s)
    {
        const float t = static_cast<float>(s) / static_cast<float>(steps);
        const int cell = cellOf(ax + dx * t, az + dz * t);
        if (cell < 0 || cell == first || cell == last)
        {
            continue;
        }
        if (blocked[static_cast<std::size_t>(cell)] != 0)
        {
            return false;
        }
    }
    return true;
}

bool NavWorld::findPath(float sx, float sz, float gx, float gz, std::vector<float>& out)
{
    out.clear();
    const int start = cellOf(sx, sz);
    const int goal = cellOf(gx, gz);
    if (start < 0 || goal < 0)
    {
        return false;
    }
    if (reuseRoute(sx, sz, gx, gz, out))
    {
        return true;
    }
    float greed = 1.0f;
    if (heuristic(start, goal) > FAR_CELLS)
    {
        greed = FAR_GREED;
    }

    const std::size_t total = static_cast<std::size_t>(NAV_WIDTH * NAV_HEIGHT);
    if (search.cost.size() != total)
    {
        search.cost.assign(total, 0.0f);
        search.parent.assign(total, -1);
        search.seen.assign(total, 0u);
        search.closed.assign(total, 0u);
    }
    ++search.stamp;
    const std::uint32_t stamp = search.stamp;

    using Entry = std::pair<float, int>;
    std::priority_queue<Entry, std::vector<Entry>, std::greater<Entry>> open;
    search.cost[static_cast<std::size_t>(start)] = 0.0f;
    search.parent[static_cast<std::size_t>(start)] = -1;
    search.seen[static_cast<std::size_t>(start)] = stamp;
    open.push(Entry{ heuristic(start, goal), start });

    int expanded = 0;
    bool found = false;
    while (!open.empty() && expanded < SEARCH_LIMIT)
    {
        const int cell = open.top().second;
        open.pop();
        const std::size_t c = static_cast<std::size_t>(cell);
        if (search.closed[c] == stamp)
        {
            continue;
        }
        search.closed[c] = stamp;
        ++expanded;
        if (cell == goal)
        {
            found = true;
            break;
        }

        const int cx = cell % NAV_WIDTH;
        const int cz = cell / NAV_WIDTH;
        for (int oz = -1; oz <= 1; ++oz)
        {
            for (int ox = -1; ox <= 1; ++ox)
            {
                const int nx = cx + ox;
                const int nz = cz + oz;
                if ((ox == 0 && oz == 0) || nx < 0 || nz < 0 || nx >= NAV_WIDTH || nz >= NAV_HEIGHT)
                {
                    continue;
                }
                const int next = nz * NAV_WIDTH + nx;
                const std::size_t n = static_cast<std::size_t>(next);
                if (search.closed[n] == stamp)
                {
                    continue;
                }
                float step = 1.0f;
                if (ox != 0 && oz != 0)
                {
                    step = DIAGONAL;
                }
                if (blocked[n] != 0)
                {
                    step += BLOCKED_COST;
                }
                const float cost = search.cost[c] + step;
                if (search.seen[n] == stamp && cost >= search.cost[n])
                {
                    continue;
                }
                search.seen[n] = stamp;
                search.cost[n] = cost;
                search.parent[n] = cell;
                open.push(Entry{ cost + heuristic(next, goal) * greed, next });
            }
        }
    }
    searched += static_cast<std::uint64_t>(expanded);
    if (!found)
    {
        return false;
    }

    search.cells.clear();
    for (int cell = goal; cell >= 0; cell = search.parent[static_cast<std::size_t>(cell)])
    {
        search.cells.push_back(cell);
    }
    std::reverse(search.cells.begin(), search.cells.end());
    smooth(sx, sz, gx, gz, out);
    rememberRoute(sx, sz, gx, gz, out);
    return true;
}

std::uint64_t NavWorld::getSearched() const
{
    return searched;
}

bool NavWorld::reuseRoute(float sx, float sz, float gx, float gz, std::vector<float>& out) const
{
    for (const NavRoute& route : routes)
    {
        const std::size_t size = route.points.size();
        if (std::hypot(route.startX - sx, route.startZ - sz) > ROUTE_REUSE
            || std::hypot(route.goalX - gx, route.goalZ - gz) > ROUTE_REUSE
            || !lineClear(sx, sz, route.points[0], route.points[1])
            || !lineClear(route.points[size - 4], route.points[size - 3], gx, gz))
        {
            continue;
        }
        out = route.points;
        out[size - 2] = gx;
        out[size - 1] = gz;
        return true;
    }
    return false;
}

void NavWorld::rememberRoute(float sx, float sz, float gx, float gz, const std::vector<float>& points)
{
    // 끝 구간을 갈아 끼우려면 중간 점이 하나는 있어야 한다.
    if (points.size() < 4 || std::hypot(gx - sx, gz - sz) < ROUTE_MIN_LENGTH)
    {
        return;
    }
    const NavRoute route{ sx, sz, gx, gz, points };
    if (routes.size() < ROUTE_MEMORY)
    {
        routes.push_back(route);
        return;
    }
    routes[nextRoute] = route;
    nextRoute = (nextRoute + 1) % ROUTE_MEMORY;
}

void NavWorld::pushOut(float& x, float& z, float radius) const
{
    // 한 벽에서 나온 자리가 옆 벽 안일 수 있어 더 밀리지 않을 때까지 되풀이한다.
    for (int pass = 0; pass < PUSH_PASSES; ++pass)
    {
        const int cell = cellOf(x, z);
        if (cell < 0)
        {
            return;
        }
        bool pushed = false;
        for (const int index : cellObstacles[static_cast<std::size_t>(cell)])
        {
            if (pushFromBox(obstacles[static_cast<std::size_t>(index)], x, z, radius))
            {
                pushed = true;
            }
        }
        if (!pushed)
        {
            return;
        }
    }
}

bool NavWorld::pushFromBox(const NavObstacle& box, float& x, float& z, float bodyRadius) const
{
    const float radius = bodyRadius + box.round;
    const float dx = x - box.x;
    const float dz = z - box.z;
    const float localX = dx * box.cosA - dz * box.sinA;
    const float localZ = dx * box.sinA + dz * box.cosA;
    const float nearX = std::clamp(localX, -box.halfX, box.halfX);
    const float nearZ = std::clamp(localZ, -box.halfZ, box.halfZ);
    float pushX = localX - nearX;
    float pushZ = localZ - nearZ;
    const float distSq = pushX * pushX + pushZ * pushZ;
    if (distSq >= radius * radius)
    {
        return false;
    }

    float moveX = 0.0f;
    float moveZ = 0.0f;
    if (distSq > 0.000001f)
    {
        const float dist = std::sqrt(distSq);
        moveX = pushX / dist * (radius - dist);
        moveZ = pushZ / dist * (radius - dist);
    }
    else
    {
        // 상자 안에 들어왔으면 가장 가까운 면으로 내보낸다.
        const float outX = box.halfX - std::abs(localX);
        const float outZ = box.halfZ - std::abs(localZ);
        if (outX < outZ)
        {
            moveX = (outX + radius) * std::copysign(1.0f, localX);
        }
        else
        {
            moveZ = (outZ + radius) * std::copysign(1.0f, localZ);
        }
    }
    // 지역 좌표의 밀어낸 양을 월드 좌표로 되돌린다.
    x += moveX * box.cosA + moveZ * box.sinA;
    z += -moveX * box.sinA + moveZ * box.cosA;
    return true;
}

const std::vector<CoverPoint>& NavWorld::getCover() const
{
    return cover;
}

void NavWorld::coverNear(float x, float z, float radius, std::vector<int>& out) const
{
    out.clear();
    if (coverBuckets.empty())
    {
        return;
    }
    const int minX = std::max(0, static_cast<int>((x - radius - NAV_ORIGIN_X) / COVER_BUCKET));
    const int maxX = std::min(COVER_COLUMNS - 1, static_cast<int>((x + radius - NAV_ORIGIN_X) / COVER_BUCKET));
    const int minZ = std::max(0, static_cast<int>((z - radius - NAV_ORIGIN_Z) / COVER_BUCKET));
    const int maxZ = std::min(COVER_ROWS - 1, static_cast<int>((z + radius - NAV_ORIGIN_Z) / COVER_BUCKET));
    for (int bz = minZ; bz <= maxZ; ++bz)
    {
        for (int bx = minX; bx <= maxX; ++bx)
        {
            for (const int index : coverBuckets[static_cast<std::size_t>(bz * COVER_COLUMNS + bx)])
            {
                const CoverPoint& point = cover[static_cast<std::size_t>(index)];
                const float dx = point.x - x;
                const float dz = point.z - z;
                if (point.valid && dx * dx + dz * dz <= radius * radius)
                {
                    out.push_back(index);
                }
            }
        }
    }
}

int NavWorld::cellOf(float x, float z) const
{
    const int cx = static_cast<int>(std::floor((x - NAV_ORIGIN_X) / NAV_CELL));
    const int cz = static_cast<int>(std::floor((z - NAV_ORIGIN_Z) / NAV_CELL));
    if (cx < 0 || cz < 0 || cx >= NAV_WIDTH || cz >= NAV_HEIGHT)
    {
        return -1;
    }
    return cz * NAV_WIDTH + cx;
}

bool NavWorld::inside(const NavObstacle& box, float x, float z, float inflate) const
{
    const float dx = x - box.x;
    const float dz = z - box.z;
    const float localX = dx * box.cosA - dz * box.sinA;
    const float localZ = dx * box.sinA + dz * box.cosA;
    return std::abs(localX) <= box.halfX + inflate && std::abs(localZ) <= box.halfZ + inflate;
}

void NavWorld::rasterize(int index)
{
    const NavObstacle& box = obstacles[static_cast<std::size_t>(index)];
    std::vector<int> cells;
    coveredCells(box, cells);
    for (const int cell : cells)
    {
        if (box.blocksPath)
        {
            blocked[static_cast<std::size_t>(cell)] = 1;
        }
        cellObstacles[static_cast<std::size_t>(cell)].push_back(index);
    }
}

void NavWorld::coveredCells(const NavObstacle& box, std::vector<int>& out) const
{
    out.clear();
    // 회전한 상자를 감싸는 반지름으로 검사할 칸 범위를 잡는다.
    const float reach = std::sqrt(box.halfX * box.halfX + box.halfZ * box.halfZ) + box.round + NAV_INFLATE;
    const int minX = std::max(0, static_cast<int>(std::floor((box.x - reach - NAV_ORIGIN_X) / NAV_CELL)));
    const int maxX = std::min(NAV_WIDTH - 1, static_cast<int>(std::floor((box.x + reach - NAV_ORIGIN_X) / NAV_CELL)));
    const int minZ = std::max(0, static_cast<int>(std::floor((box.z - reach - NAV_ORIGIN_Z) / NAV_CELL)));
    const int maxZ = std::min(NAV_HEIGHT - 1, static_cast<int>(std::floor((box.z + reach - NAV_ORIGIN_Z) / NAV_CELL)));
    for (int cz = minZ; cz <= maxZ; ++cz)
    {
        for (int cx = minX; cx <= maxX; ++cx)
        {
            const float x = NAV_ORIGIN_X + (static_cast<float>(cx) + 0.5f) * NAV_CELL;
            const float z = NAV_ORIGIN_Z + (static_cast<float>(cz) + 0.5f) * NAV_CELL;
            if (!inside(box, x, z, box.round + NAV_INFLATE))
            {
                continue;
            }
            out.push_back(cz * NAV_WIDTH + cx);
        }
    }
}

void NavWorld::addCoverEdges(const NavObstacle& box)
{
    // 네 면을 따라 COVER_STEP마다, 면에서 COVER_OFFSET 떨어진 곳에 엄폐 지점을 둔다.
    const float axisXx = box.cosA;
    const float axisXz = -box.sinA;
    const float axisZx = box.sinA;
    const float axisZz = box.cosA;
    for (int side = -1; side <= 1; side += 2)
    {
        const float s = static_cast<float>(side);
        const int alongX = std::max(1, static_cast<int>(box.halfX * 2.0f / COVER_STEP));
        for (int k = 0; k < alongX; ++k)
        {
            const float u = -box.halfX + (static_cast<float>(k) + 0.5f) * box.halfX * 2.0f / static_cast<float>(alongX);
            const float v = s * (box.halfZ + COVER_OFFSET);
            addCoverPoint(box.x + axisXx * u + axisZx * v, box.z + axisXz * u + axisZz * v, axisZx * s, axisZz * s);
        }
        const int alongZ = std::max(1, static_cast<int>(box.halfZ * 2.0f / COVER_STEP));
        for (int k = 0; k < alongZ; ++k)
        {
            const float v = -box.halfZ + (static_cast<float>(k) + 0.5f) * box.halfZ * 2.0f / static_cast<float>(alongZ);
            const float u = s * (box.halfX + COVER_OFFSET);
            addCoverPoint(box.x + axisXx * u + axisZx * v, box.z + axisXz * u + axisZz * v, axisXx * s, axisXz * s);
        }
    }
}

void NavWorld::addCoverPoint(float x, float z, float normalX, float normalZ)
{
    const int cell = cellOf(x, z);
    if (cell < 0)
    {
        return;
    }
    for (const int index : cellObstacles[static_cast<std::size_t>(cell)])
    {
        const NavObstacle& other = obstacles[static_cast<std::size_t>(index)];
        if (inside(other, x, z, other.round + UNIT_RADIUS * 0.5f))
        {
            return;
        }
    }
    if (coverBuckets.empty())
    {
        coverBuckets.resize(static_cast<std::size_t>(COVER_COLUMNS * COVER_ROWS));
    }
    const int bx = std::clamp(static_cast<int>((x - NAV_ORIGIN_X) / COVER_BUCKET), 0, COVER_COLUMNS - 1);
    const int bz = std::clamp(static_cast<int>((z - NAV_ORIGIN_Z) / COVER_BUCKET), 0, COVER_ROWS - 1);
    coverBuckets[static_cast<std::size_t>(bz * COVER_COLUMNS + bx)].push_back(static_cast<int>(cover.size()));
    cover.push_back(CoverPoint{ x, z, normalX, normalZ, true });
}

void NavWorld::hideCoveredPoints(const NavObstacle& box)
{
    std::vector<int> near;
    coverNear(box.x, box.z, std::hypot(box.halfX, box.halfZ) + UNIT_RADIUS, near);
    for (const int index : near)
    {
        CoverPoint& point = cover[static_cast<std::size_t>(index)];
        if (inside(box, point.x, point.z, UNIT_RADIUS * 0.5f))
        {
            point.valid = false;
        }
    }
}

void NavWorld::smooth(float sx, float sz, float gx, float gz, std::vector<float>& out) const
{
    // 칸 경로에서 직선으로 바로 갈 수 있는 가장 먼 칸까지 건너뛴다.
    float fromX = sx;
    float fromZ = sz;
    const std::size_t count = search.cells.size();
    std::size_t index = 0;
    while (index + 1 < count)
    {
        std::size_t far = index + 1;
        // 너무 먼 칸까지 매번 검사하지 않도록 앞쪽 일정 범위만 본다.
        const std::size_t reach = std::min(count - 1, index + SMOOTH_REACH);
        for (std::size_t k = reach; k > index + 1; --k)
        {
            const int cell = search.cells[k];
            const float x = NAV_ORIGIN_X + (static_cast<float>(cell % NAV_WIDTH) + 0.5f) * NAV_CELL;
            const float z = NAV_ORIGIN_Z + (static_cast<float>(cell / NAV_WIDTH) + 0.5f) * NAV_CELL;
            if (lineClear(fromX, fromZ, x, z))
            {
                far = k;
                break;
            }
        }
        if (far == count - 1)
        {
            break;
        }
        const int cell = search.cells[far];
        fromX = NAV_ORIGIN_X + (static_cast<float>(cell % NAV_WIDTH) + 0.5f) * NAV_CELL;
        fromZ = NAV_ORIGIN_Z + (static_cast<float>(cell / NAV_WIDTH) + 0.5f) * NAV_CELL;
        out.push_back(fromX);
        out.push_back(fromZ);
        index = far;
    }
    out.push_back(gx);
    out.push_back(gz);
}

float NavWorld::heuristic(int a, int b) const
{
    const float dx = static_cast<float>(std::abs(a % NAV_WIDTH - b % NAV_WIDTH));
    const float dz = static_cast<float>(std::abs(a / NAV_WIDTH - b / NAV_WIDTH));
    return std::max(dx, dz) + (DIAGONAL - 1.0f) * std::min(dx, dz);
}
