#include "vegetation_planner.hpp"
#include "canvas_area.hpp"
#include "map_area.hpp"

#include <algorithm>
#include <cmath>

constexpr float TREE_STEP = 7.5f;
constexpr float BRUSH_STEP = 4.2f;
constexpr float WOOD_SCALE = 95.0f; // 숲과 풀밭이 바뀌는 크기
constexpr float CREEK_REACH = 26.0f;
constexpr float BRUSH_CHANCE = 0.42f;
constexpr float BACKDROP = 200.0f;   // 맵 밖으로 숲을 촘촘하게 잇는 폭
constexpr float FAR_TREES = 0.45f;   // 그보다 먼 곳에 나무가 서는 비율
constexpr float FULL_TURN = 6.2831853f;

VegetationPlanner::VegetationPlanner(std::uint64_t seed, const MapNoise& noise, const MapRules& rules,
    const std::vector<MapChoices>& habitats)
    : random(seed ^ 0x7EE5ull), noise(noise), rules(rules), habitats(habitats)
{
}

void VegetationPlanner::build(MapCanvas& canvas, const MapPlan& plan)
{
    plantTrees(canvas, plan);
    plantUndergrowth(canvas, plan);
}

void VegetationPlanner::plantTrees(MapCanvas& canvas, const MapPlan& plan)
{
    for (float z = CANVAS_ORIGIN_Z; z < CANVAS_ORIGIN_Z + CANVAS_SIZE_Z; z += TREE_STEP)
    {
        for (float x = CANVAS_ORIGIN_X; x < CANVAS_ORIGIN_X + CANVAS_SIZE_X; x += TREE_STEP)
        {
            const MapPoint at{ x + random.range(-3.2f, 3.2f), z + random.range(-3.2f, 3.2f) };
            const int use = canvas.ground.useAt(at.x, at.z);
            const bool creekside = nearCreek(plan, at);
            float chance = 0.04f + std::clamp((noise.layered(at.x, at.z, WOOD_SCALE) - 0.47f) * 3.2f, 0.0f, 0.5f);
            if (!isWild(use))
            {
                chance = 0.5f; // 가꾼 땅은 숲 무늬와 상관없이 심는다
            }
            chance *= rules.uses[use].treeRate;
            if (creekside)
            {
                chance = rules.creekTrees;
            }
            if (inSite(plan, at))
            {
                chance *= rules.siteTrees;
            }
            const bool near = at.x > MAP_ORIGIN_X - BACKDROP && at.x < MAP_ORIGIN_X + MAP_SIZE_X + BACKDROP
                && at.z > MAP_ORIGIN_Z - BACKDROP && at.z < MAP_ORIGIN_Z + MAP_SIZE_Z + BACKDROP;
            if (!near)
            {
                chance *= FAR_TREES;
            }
            if (!random.chance(chance))
            {
                continue;
            }
            const int model = pickTree(at, use, creekside);
            MapBox trunk;
            trunk.center = at;
            trunk.halfX = 0.6f;
            trunk.halfZ = 0.6f;
            // 수관이 넓은 나무일수록 건물에서 떨어뜨린다.
            const float room = std::max(1.6f, canvas.footprints[static_cast<std::size_t>(model)].sizeX * 0.3f);
            if ((canvas.grid.flagsUnder(trunk, 0.4f) & TAKEN_ANY) == 0
                && (canvas.grid.flagsUnder(trunk, room) & TAKEN_SOLID) == 0)
            {
                placer.add(canvas, model, at, random.range(0.0f, FULL_TURN), random.range(0.75f, 1.2f));
            }
        }
    }
}

void VegetationPlanner::plantUndergrowth(MapCanvas& canvas, const MapPlan& plan)
{
    for (float z = MAP_ORIGIN_Z + 4.0f; z < MAP_ORIGIN_Z + MAP_SIZE_Z - 4.0f; z += BRUSH_STEP)
    {
        for (float x = MAP_ORIGIN_X + 4.0f; x < MAP_ORIGIN_X + MAP_SIZE_X - 4.0f; x += BRUSH_STEP)
        {
            const MapPoint at{ x + random.range(-2.0f, 2.0f), z + random.range(-2.0f, 2.0f) };
            if (canvas.grid.flagsAt(at.x, at.z) != 0)
            {
                continue;
            }
            const int use = canvas.ground.useAt(at.x, at.z);
            const bool wild = isWild(use);
            const float grass = 0.12f + noise.smooth(at.x - 200.0f, at.z, 40.0f) * 0.35f;
            int habitat = HABITAT_GRASS;
            float chance = grass * rules.uses[use].treeRate;
            if (wild && random.chance(rules.brushWild))
            {
                habitat = HABITAT_BRUSH;
                if (nearCreek(plan, at))
                {
                    habitat = HABITAT_BRUSH_WET;
                }
                chance = BRUSH_CHANCE;
            }
            else if (!wild && random.chance(rules.brushTown))
            {
                habitat = HABITAT_BRUSH_WET;
                chance = rules.uses[use].treeRate;
            }
            if (random.chance(chance))
            {
                const int model = pickFrom(habitat);
                placer.add(canvas, model, at, random.range(0.0f, FULL_TURN), random.range(1.0f, 1.9f));
            }
        }
    }
}

int VegetationPlanner::pickTree(const MapPoint& at, int use, bool creekside)
{
    if (creekside)
    {
        return pickFrom(HABITAT_CREEK);
    }
    if (!isWild(use))
    {
        return pickFrom(HABITAT_TOWN);
    }
    const float east = std::clamp((at.x - MAP_ORIGIN_X) / static_cast<float>(MAP_SIZE_X)
            + (noise.smooth(at.x, at.z + 400.0f, 260.0f) - 0.5f) * 0.5f, 0.0f, 1.0f);
    if (random.chance(east))
    {
        return pickFrom(HABITAT_EAST);
    }
    return pickFrom(HABITAT_WEST);
}

int VegetationPlanner::pickFrom(int habitat)
{
    return random.pick(habitats[static_cast<std::size_t>(habitat)]);
}

bool VegetationPlanner::isWild(int use) const
{
    return use == USE_NONE || use == USE_PARK || use == USE_RURAL;
}

bool VegetationPlanner::nearCreek(const MapPlan& plan, const MapPoint& at) const
{
    for (const MapPoint& point : plan.creek)
    {
        const float dx = point.x - at.x;
        const float dz = point.z - at.z;
        if (dx * dx + dz * dz < CREEK_REACH * CREEK_REACH)
        {
            return true;
        }
    }
    return false;
}

bool VegetationPlanner::inSite(const MapPlan& plan, const MapPoint& at) const
{
    for (const MapSite& site : plan.sites)
    {
        if (at.x > site.rect.x0 && at.x < site.rect.x1 && at.z > site.rect.z0 && at.z < site.rect.z1)
        {
            return true;
        }
    }
    return false;
}
