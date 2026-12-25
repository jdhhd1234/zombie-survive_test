#include "flow_fields.hpp"

#include <algorithm>
#include <cmath>

constexpr std::size_t FLOW_MEMORY = 24;
constexpr float FLOW_SHARE = 16.0f;       // 목적지가 이만큼 가까우면 같은 지도를 쓴다
constexpr int FLOW_NEAR = 12 * FLOW_STRAIGHT; // 이보다 가까우면 저마다 자기 자리로 간다
constexpr int FLOW_CELLS_PER_STEP = 16000;
constexpr std::uint32_t FLOW_KEEP = 30;   // 이 단계 수만큼 아무도 안 쓴 지도만 다시 쓴다
constexpr int FLOW_LOOK = 16;             // 한 번에 내다보는 칸 수

void FlowFields::begin(const NavWorld& nav)
{
    ++step;
    budget = FLOW_CELLS_PER_STEP;
    if (nav.getRevision() != revision)
    {
        revision = nav.getRevision();
        fields.clear();
    }
}

int FlowFields::aim(const NavWorld& nav, float x, float z, float goalX, float goalZ, float& outX, float& outZ)
{
    const int index = findField(nav, goalX, goalZ);
    if (index < 0)
    {
        return FLOW_NONE;
    }
    FlowField& field = fields[static_cast<std::size_t>(index)];
    int cell = localCell(field, x, z);
    if (cell < 0)
    {
        return FLOW_NONE;
    }
    field.usedAt = step;
    if (!reach(nav, field, cell))
    {
        return FLOW_PENDING;
    }
    // 끝까지 퍼졌는데도 비용이 없으면 닿을 수 없는 칸이다.
    const int cost = field.cost[static_cast<std::size_t>(cell)];
    if (cost == FLOW_UNKNOWN || cost < FLOW_NEAR)
    {
        return FLOW_NONE;
    }

    trail.clear();
    for (int i = 0; i < FLOW_LOOK; ++i)
    {
        cell = field.next[static_cast<std::size_t>(cell)];
        trail.push_back(cell);
    }
    // 바로 걸어갈 수 있는 먼 칸을 고른다. 다 막혔으면 바로 옆 칸으로 간다.
    int pick = FLOW_LOOK - 1;
    while (pick > 0 && !nav.lineClear(x, z, cellX(field, trail[static_cast<std::size_t>(pick)]),
        cellZ(field, trail[static_cast<std::size_t>(pick)])))
    {
        pick = pick * 2 / 3;
    }
    outX = cellX(field, trail[static_cast<std::size_t>(pick)]);
    outZ = cellZ(field, trail[static_cast<std::size_t>(pick)]);
    return FLOW_FOUND;
}

int FlowFields::findField(const NavWorld& nav, float goalX, float goalZ)
{
    int best = -1;
    float bestSq = FLOW_SHARE * FLOW_SHARE;
    int oldest = -1;
    for (std::size_t i = 0; i < fields.size(); ++i)
    {
        const float dx = fields[i].goalX - goalX;
        const float dz = fields[i].goalZ - goalZ;
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq < bestSq)
        {
            bestSq = distanceSq;
            best = static_cast<int>(i);
        }
        if (oldest < 0 || fields[i].usedAt < fields[static_cast<std::size_t>(oldest)].usedAt)
        {
            oldest = static_cast<int>(i);
        }
    }
    if (best >= 0)
    {
        return best;
    }
    if (fields.size() < FLOW_MEMORY)
    {
        fields.emplace_back();
        oldest = static_cast<int>(fields.size()) - 1;
    }
    else if (step - fields[static_cast<std::size_t>(oldest)].usedAt < FLOW_KEEP)
    {
        return -1;
    }
    open(nav, fields[static_cast<std::size_t>(oldest)], goalX, goalZ);
    return oldest;
}

void FlowFields::open(const NavWorld& nav, FlowField& field, float goalX, float goalZ)
{
    const int goal = nav.cellOf(goalX, goalZ);
    int goalColumn = 0;
    int goalRow = 0;
    if (goal >= 0)
    {
        goalColumn = goal % NAV_WIDTH;
        goalRow = goal / NAV_WIDTH;
    }
    field.goalX = goalX;
    field.goalZ = goalZ;
    field.usedAt = step;
    field.left = std::clamp(goalColumn - FLOW_SPAN / 2, 0, NAV_WIDTH - FLOW_SPAN);
    field.top = std::clamp(goalRow - FLOW_SPAN / 2, 0, NAV_HEIGHT - FLOW_SPAN);
    field.cost.assign(static_cast<std::size_t>(FLOW_SPAN * FLOW_SPAN), FLOW_UNKNOWN);
    field.next.assign(static_cast<std::size_t>(FLOW_SPAN * FLOW_SPAN), 0);
    for (std::vector<int>& bucket : field.open)
    {
        bucket.clear();
    }
    field.reached = 0;
    field.waiting = 0;
    if (goal < 0)
    {
        return;
    }
    const int cell = (goalRow - field.top) * FLOW_SPAN + goalColumn - field.left;
    field.cost[static_cast<std::size_t>(cell)] = 0;
    field.next[static_cast<std::size_t>(cell)] = cell;
    field.open[0].push_back(cell);
    field.waiting = 1;
}

bool FlowFields::reach(const NavWorld& nav, FlowField& field, int cell)
{
    while (field.cost[static_cast<std::size_t>(cell)] > field.reached && field.waiting > 0)
    {
        std::vector<int>& bucket = field.open[static_cast<std::size_t>(field.reached % FLOW_BUCKETS)];
        while (!bucket.empty())
        {
            if (budget <= 0)
            {
                return false;
            }
            const int from = bucket.back();
            bucket.pop_back();
            --field.waiting;
            // 더 싼 길로 이미 처리한 칸은 건너뛴다.
            if (field.cost[static_cast<std::size_t>(from)] == field.reached)
            {
                --budget;
                expand(nav, field, from);
            }
        }
        ++field.reached;
    }
    return true;
}

void FlowFields::expand(const NavWorld& nav, FlowField& field, int cell)
{
    const int column = cell % FLOW_SPAN;
    const int row = cell / FLOW_SPAN;
    // 거꾸로 퍼지므로 옆 칸에서 이 칸으로 들어오는 비용을 더한다.
    int enter = 0;
    if (nav.isCellBlocked((row + field.top) * NAV_WIDTH + column + field.left))
    {
        enter = FLOW_BLOCKED;
    }
    for (int oz = -1; oz <= 1; ++oz)
    {
        for (int ox = -1; ox <= 1; ++ox)
        {
            const int nx = column + ox;
            const int nz = row + oz;
            if ((ox == 0 && oz == 0) || nx < 0 || nz < 0 || nx >= FLOW_SPAN || nz >= FLOW_SPAN)
            {
                continue;
            }
            int cost = field.reached + enter + FLOW_STRAIGHT;
            if (ox != 0 && oz != 0)
            {
                cost = field.reached + enter + FLOW_DIAGONAL;
            }
            const int near = nz * FLOW_SPAN + nx;
            if (cost < field.cost[static_cast<std::size_t>(near)])
            {
                field.cost[static_cast<std::size_t>(near)] = cost;
                field.next[static_cast<std::size_t>(near)] = cell;
                field.open[static_cast<std::size_t>(cost % FLOW_BUCKETS)].push_back(near);
                ++field.waiting;
            }
        }
    }
}

int FlowFields::localCell(const FlowField& field, float x, float z) const
{
    const int column = static_cast<int>(std::floor((x - NAV_ORIGIN_X) / NAV_CELL)) - field.left;
    const int row = static_cast<int>(std::floor((z - NAV_ORIGIN_Z) / NAV_CELL)) - field.top;
    if (column < 0 || row < 0 || column >= FLOW_SPAN || row >= FLOW_SPAN)
    {
        return -1;
    }
    return row * FLOW_SPAN + column;
}

float FlowFields::cellX(const FlowField& field, int cell) const
{
    return NAV_ORIGIN_X + (static_cast<float>(cell % FLOW_SPAN + field.left) + 0.5f) * NAV_CELL;
}

float FlowFields::cellZ(const FlowField& field, int cell) const
{
    return NAV_ORIGIN_Z + (static_cast<float>(cell / FLOW_SPAN + field.top) + 0.5f) * NAV_CELL;
}
