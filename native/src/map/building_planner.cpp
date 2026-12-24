#include "building_planner.hpp"

#include <cmath>

constexpr float QUARTER_TURN = 1.5707963f;
constexpr float INNER_STEP = 5.0f;

BuildingPlanner::BuildingPlanner(std::uint64_t seed)
    : random(seed ^ 0xB111D1ull)
{
}

std::vector<MapPlacement> BuildingPlanner::lineEdge(MapCanvas& canvas, const MapBlock& block, const MapWarp& warp,
    int edge, const UseRule& rule, float alley, const MapChoices& choices)
{
    // 변마다 길을 따라가는 방향과 블록 안쪽 방향
    constexpr float ALONG_X[4] = { 1.0f, 0.0f, 1.0f, 0.0f };
    constexpr float ALONG_Z[4] = { 0.0f, 1.0f, 0.0f, 1.0f };
    constexpr float INWARD_X[4] = { 0.0f, -1.0f, 0.0f, 1.0f };
    constexpr float INWARD_Z[4] = { 1.0f, 0.0f, -1.0f, 0.0f };
    std::vector<MapPlacement> placed;
    MapPoint start{ block.rect.x0, block.rect.z0 };
    if (edge == 1)
    {
        start.x = block.rect.x1;
    }
    if (edge == 2)
    {
        start.z = block.rect.z1;
    }
    float length = block.rect.x1 - block.rect.x0;
    if (ALONG_Z[edge] > 0.0f)
    {
        length = block.rect.z1 - block.rect.z0;
    }
    const float turn = std::atan2(-INWARD_X[edge], -INWARD_Z[edge]) - std::atan2(ALONG_X[edge], ALONG_Z[edge]);
    float along = rule.setback * 0.6f + random.range(0.0f, 4.0f);
    while (along < length)
    {
        if (!random.chance(rule.lotChance))
        {
            along += random.range(12.0f, 22.0f);
            continue;
        }
        const int model = random.pick(choices);
        const MapFootprint& foot = canvas.footprints[static_cast<std::size_t>(model)];
        if (along + foot.sizeX + 2.0f > length)
        {
            along += 6.0f;
            continue;
        }
        const float inward = rule.setback + random.range(0.0f, 1.5f) + foot.sizeZ * 0.5f;
        const float middle = along + foot.sizeX * 0.5f;
        const MapPoint flat{ start.x + ALONG_X[edge] * middle + INWARD_X[edge] * inward,
            start.z + ALONG_Z[edge] * middle + INWARD_Z[edge] * inward };
        const MapPoint at = warp.apply(flat);
        const float yaw = warp.yawAlong(flat, ALONG_X[edge], ALONG_Z[edge]) + turn;
        if (!placer.place(canvas, model, at, yaw, alley, TAKEN_ANY))
        {
            along += 3.0f;
            continue;
        }
        placed.push_back(MapPlacement{ model, at.x, at.z, yaw, 1.0f });
        along += foot.sizeX + alley + 0.6f + random.range(0.0f, 2.0f);
    }
    return placed;
}

void BuildingPlanner::fillInside(MapCanvas& canvas, const MapBlock& block, const MapWarp& warp, const UseRule& rule,
    float alley, const MapChoices& choices)
{
    const float margin = rule.setback + 4.0f;
    for (float z = block.rect.z0 + margin; z < block.rect.z1 - margin; z += INNER_STEP)
    {
        for (float x = block.rect.x0 + margin; x < block.rect.x1 - margin; x += INNER_STEP)
        {
            if (!random.chance(rule.innerChance))
            {
                continue;
            }
            const MapPoint flat{ x, z };
            const int model = random.pick(choices);
            const float yaw = warp.yawAlong(flat, 0.0f, 1.0f) + QUARTER_TURN * static_cast<float>(random.index(4));
            placer.place(canvas, model, warp.apply(flat), yaw, alley, TAKEN_ANY);
        }
    }
}
