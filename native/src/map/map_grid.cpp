#include "map_grid.hpp"
#include "canvas_area.hpp"

#include <algorithm>
#include <cmath>

constexpr float SAMPLE = 0.7f; // 돌아간 상자도 칸을 빠뜨리지 않는 간격

MapGrid::MapGrid()
    : cells(static_cast<std::size_t>(CANVAS_SIZE_X) * CANVAS_SIZE_Z, 0)
{
}

void MapGrid::paintBox(const MapBox& box, std::uint8_t flag)
{
    const float cosA = std::cos(box.yaw);
    const float sinA = std::sin(box.yaw);
    const int stepsX = static_cast<int>(std::ceil(box.halfX * 2.0f / SAMPLE));
    const int stepsZ = static_cast<int>(std::ceil(box.halfZ * 2.0f / SAMPLE));
    for (int i = 0; i <= stepsX; ++i)
    {
        const float u = -box.halfX + box.halfX * 2.0f * static_cast<float>(i) / static_cast<float>(std::max(1, stepsX));
        for (int k = 0; k <= stepsZ; ++k)
        {
            const float v
                = -box.halfZ + box.halfZ * 2.0f * static_cast<float>(k) / static_cast<float>(std::max(1, stepsZ));
            const int column = static_cast<int>(std::floor(box.center.x + u * cosA + v * sinA)) - CANVAS_ORIGIN_X;
            const int row = static_cast<int>(std::floor(box.center.z - u * sinA + v * cosA)) - CANVAS_ORIGIN_Z;
            if (column >= 0 && row >= 0 && column < CANVAS_SIZE_X && row < CANVAS_SIZE_Z)
            {
                cells[static_cast<std::size_t>(row) * CANVAS_SIZE_X + static_cast<std::size_t>(column)] |= flag;
            }
        }
    }
}

void MapGrid::paintRect(const MapRect& rect, std::uint8_t flag)
{
    MapBox box;
    box.center = MapPoint{ (rect.x0 + rect.x1) * 0.5f, (rect.z0 + rect.z1) * 0.5f };
    box.halfX = (rect.x1 - rect.x0) * 0.5f;
    box.halfZ = (rect.z1 - rect.z0) * 0.5f;
    paintBox(box, flag);
}

void MapGrid::paintDisc(const MapPoint& center, float radius, std::uint8_t flag)
{
    const int first = static_cast<int>(std::floor(center.z - radius));
    const int last = static_cast<int>(std::floor(center.z + radius));
    for (int z = first; z <= last; ++z)
    {
        const float offset = static_cast<float>(z) + 0.5f - center.z;
        const float reach = std::sqrt(std::max(0.0f, radius * radius - offset * offset));
        for (int x = static_cast<int>(std::floor(center.x - reach)); x <= static_cast<int>(center.x + reach); ++x)
        {
            const int column = x - CANVAS_ORIGIN_X;
            const int row = z - CANVAS_ORIGIN_Z;
            if (column >= 0 && row >= 0 && column < CANVAS_SIZE_X && row < CANVAS_SIZE_Z)
            {
                cells[static_cast<std::size_t>(row) * CANVAS_SIZE_X + static_cast<std::size_t>(column)] |= flag;
            }
        }
    }
}

std::uint8_t MapGrid::flagsUnder(const MapBox& box, float grow) const
{
    const float cosA = std::cos(box.yaw);
    const float sinA = std::sin(box.yaw);
    const float halfX = box.halfX + grow;
    const float halfZ = box.halfZ + grow;
    const int stepsX = std::max(1, static_cast<int>(std::ceil(halfX * 2.0f / SAMPLE)));
    const int stepsZ = std::max(1, static_cast<int>(std::ceil(halfZ * 2.0f / SAMPLE)));
    std::uint8_t found = 0;
    for (int i = 0; i <= stepsX; ++i)
    {
        const float u = -halfX + halfX * 2.0f * static_cast<float>(i) / static_cast<float>(stepsX);
        for (int k = 0; k <= stepsZ; ++k)
        {
            const float v = -halfZ + halfZ * 2.0f * static_cast<float>(k) / static_cast<float>(stepsZ);
            found |= flagsAt(box.center.x + u * cosA + v * sinA, box.center.z - u * sinA + v * cosA);
        }
    }
    return found;
}

std::uint8_t MapGrid::flagsAt(float x, float z) const
{
    const int column = static_cast<int>(std::floor(x)) - CANVAS_ORIGIN_X;
    const int row = static_cast<int>(std::floor(z)) - CANVAS_ORIGIN_Z;
    if (column < 0 || row < 0 || column >= CANVAS_SIZE_X || row >= CANVAS_SIZE_Z)
    {
        return TAKEN_CLOSED;
    }
    return cells[static_cast<std::size_t>(row) * CANVAS_SIZE_X + static_cast<std::size_t>(column)];
}
