#include "vision_map.hpp"

#include <algorithm>
#include <cmath>

void VisionMap::update(const CrowdData& crowd, const std::vector<Spotter>& spotters)
{
    cells.assign(static_cast<std::size_t>(VISION_WIDTH * VISION_HEIGHT), 0);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.kind[i] <= UNIT_KIND_ENGINEER)
        {
            mark(crowd.x[i], crowd.z[i], SOLDIER_SIGHT);
        }
    }
    for (const Spotter& spotter : spotters)
    {
        mark(spotter.x, spotter.z, spotter.radius);
    }
}

bool VisionMap::isSeen(float x, float z) const
{
    if (cells.empty())
    {
        return true;
    }
    const int cell = findCell(x, z);
    return cell >= 0 && cells[static_cast<std::size_t>(cell)] != 0;
}

const std::vector<std::uint8_t>& VisionMap::getCells() const
{
    return cells;
}

void VisionMap::countZombies(const CrowdData& crowd, std::vector<std::uint8_t>& counts) const
{
    counts.assign(static_cast<std::size_t>(VISION_WIDTH * VISION_HEIGHT), 0);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const int cell = findCell(crowd.x[i], crowd.z[i]);
        if (crowd.kind[i] != UNIT_KIND_ZOMBIE || cell < 0 || !isSeen(crowd.x[i], crowd.z[i]))
        {
            continue;
        }
        std::uint8_t& count = counts[static_cast<std::size_t>(cell)];
        if (count < 255)
        {
            ++count;
        }
    }
}

int VisionMap::findCell(float x, float z) const
{
    const int column = static_cast<int>(std::floor((x - VISION_ORIGIN_X) / VISION_CELL));
    const int row = static_cast<int>(std::floor((z - VISION_ORIGIN_Z) / VISION_CELL));
    if (column < 0 || column >= VISION_WIDTH || row < 0 || row >= VISION_HEIGHT)
    {
        return -1;
    }
    return row * VISION_WIDTH + column;
}

void VisionMap::mark(float x, float z, float radius)
{
    // 칸 중심이 시야 반지름 안에 있으면 보인다.
    const float column = (x - VISION_ORIGIN_X) / VISION_CELL - 0.5f;
    const float row = (z - VISION_ORIGIN_Z) / VISION_CELL - 0.5f;
    const float reach = radius / VISION_CELL;
    const int firstRow = std::max(0, static_cast<int>(std::ceil(row - reach)));
    const int lastRow = std::min(VISION_HEIGHT - 1, static_cast<int>(std::floor(row + reach)));
    for (int r = firstRow; r <= lastRow; ++r)
    {
        const float dz = static_cast<float>(r) - row;
        const float half = std::sqrt(std::max(0.0f, reach * reach - dz * dz));
        const int first = std::max(0, static_cast<int>(std::ceil(column - half)));
        const int last = std::min(VISION_WIDTH - 1, static_cast<int>(std::floor(column + half)));
        if (first <= last)
        {
            std::fill(cells.begin() + r * VISION_WIDTH + first, cells.begin() + r * VISION_WIDTH + last + 1,
                static_cast<std::uint8_t>(255));
        }
    }
}
