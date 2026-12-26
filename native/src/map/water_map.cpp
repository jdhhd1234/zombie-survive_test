#include "water_map.hpp"
#include "map_area.hpp"

#include <algorithm>
#include <cmath>

constexpr float PAINT_STEP = 1.0f;
constexpr float BOX_STEP = 4.0f;
constexpr float BRIDGE_ROOM = 1.5f; // 다리 난간 밖으로 물을 이만큼 더 비운다

void WaterMap::paint(MapGrid& grid, const std::vector<std::vector<MapPoint>>& water) const
{
    for (const std::vector<MapPoint>& shore : water)
    {
        const MapRect area = bounds(shore);
        for (float z = std::floor(area.z0) + 0.5f; z < area.z1; z += PAINT_STEP)
        {
            for (float x = std::floor(area.x0) + 0.5f; x < area.x1; x += PAINT_STEP)
            {
                if (contains(shore, x, z))
                {
                    grid.paintDisc(MapPoint{ x, z }, 0.5f, TAKEN_CREEK);
                }
            }
        }
    }
}

std::vector<float> WaterMap::findBoxes(
    const MapGrid& grid, const std::vector<std::vector<MapPoint>>& water) const
{
    std::vector<float> boxes;
    for (const std::vector<MapPoint>& shore : water)
    {
        // 유닛이 다니는 곳의 물만 막으면 된다.
        MapRect area = bounds(shore);
        area.x0 = std::max(area.x0, static_cast<float>(MAP_ORIGIN_X));
        area.z0 = std::max(area.z0, static_cast<float>(MAP_ORIGIN_Z));
        area.x1 = std::min(area.x1, static_cast<float>(MAP_ORIGIN_X + MAP_SIZE_X));
        area.z1 = std::min(area.z1, static_cast<float>(MAP_ORIGIN_Z + MAP_SIZE_Z));
        for (float z = area.z0 + BOX_STEP * 0.5f; z < area.z1; z += BOX_STEP)
        {
            // 가로로 이어진 칸을 상자 하나로 묶는다.
            float first = 0.0f;
            float width = 0.0f;
            for (float x = area.x0 + BOX_STEP * 0.5f; x < area.x1 + BOX_STEP; x += BOX_STEP)
            {
                const MapBox cell{ MapPoint{ x, z }, BOX_STEP * 0.5f, BOX_STEP * 0.5f, 0.0f };
                const bool wet = contains(shore, x, z) && (grid.flagsUnder(cell, BRIDGE_ROOM) & TAKEN_ROAD) == 0;
                if (wet)
                {
                    if (width == 0.0f)
                    {
                        first = x - BOX_STEP * 0.5f;
                    }
                    width += BOX_STEP;
                    continue;
                }
                if (width > 0.0f)
                {
                    boxes.insert(boxes.end(), { first + width * 0.5f, z, width, BOX_STEP });
                    width = 0.0f;
                }
            }
        }
    }
    return boxes;
}

bool WaterMap::contains(const std::vector<MapPoint>& shore, float x, float z) const
{
    bool inside = false;
    for (std::size_t i = 0; i < shore.size(); ++i)
    {
        const MapPoint& a = shore[i];
        const MapPoint& b = shore[(i + 1) % shore.size()];
        if ((a.z > z) != (b.z > z) && x < a.x + (b.x - a.x) * (z - a.z) / (b.z - a.z))
        {
            inside = !inside;
        }
    }
    return inside;
}

MapRect WaterMap::bounds(const std::vector<MapPoint>& shore) const
{
    MapRect area{ shore.front().x, shore.front().z, shore.front().x, shore.front().z };
    for (const MapPoint& point : shore)
    {
        area.x0 = std::min(area.x0, point.x);
        area.x1 = std::max(area.x1, point.x);
        area.z0 = std::min(area.z0, point.z);
        area.z1 = std::max(area.z1, point.z);
    }
    return area;
}
