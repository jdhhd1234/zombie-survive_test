#include "spatial_grid.hpp"

#include <algorithm>
#include <cmath>
#include <cstdint>

void SpatialGrid::build(const CrowdData& crowd, const std::vector<std::uint8_t>& include, float size)
{
    cellSize = size;
    columns = 0;
    rows = 0;
    items.clear();
    cellOfItem.assign(crowd.x.size(), -1);

    bool any = false;
    float maxX = 0.0f;
    float maxZ = 0.0f;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (include[i] == 0)
        {
            continue;
        }
        if (!any)
        {
            minX = maxX = crowd.x[i];
            minZ = maxZ = crowd.z[i];
            any = true;
        }
        minX = std::min(minX, crowd.x[i]);
        maxX = std::max(maxX, crowd.x[i]);
        minZ = std::min(minZ, crowd.z[i]);
        maxZ = std::max(maxZ, crowd.z[i]);
    }
    if (!any)
    {
        bucketStart.assign(1, 0);
        return;
    }

    columns = static_cast<int>((maxX - minX) / cellSize) + 1;
    rows = static_cast<int>((maxZ - minZ) / cellSize) + 1;
    const std::size_t bucketCount = static_cast<std::size_t>(GRID_BUCKETS);

    // 묶음마다 개수를 센 뒤 누적합으로 시작 위치를 정한다.
    bucketStart.assign(bucketCount + 1, 0);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (include[i] == 0)
        {
            continue;
        }
        const int cell = clampRow(crowd.z[i]) * columns + clampColumn(crowd.x[i]);
        cellOfItem[i] = cell;
        ++bucketStart[static_cast<std::size_t>(bucketOf(cell)) + 1];
    }
    for (std::size_t bucket = 0; bucket < bucketCount; ++bucket)
    {
        bucketStart[bucket + 1] += bucketStart[bucket];
    }

    items.resize(static_cast<std::size_t>(bucketStart[bucketCount]));
    std::vector<int> cursor(bucketStart.begin(), bucketStart.end() - 1);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (cellOfItem[i] >= 0)
        {
            const std::size_t bucket = static_cast<std::size_t>(bucketOf(cellOfItem[i]));
            items[static_cast<std::size_t>(cursor[bucket]++)] = static_cast<int>(i);
        }
    }
}

void SpatialGrid::query(float x, float z, float radius, std::vector<int>& out) const
{
    out.clear();
    if (columns == 0)
    {
        return;
    }
    // 격자 밖을 검색하면 가장자리 칸으로 당겨지므로 먼저 걸러 낸다.
    const float maxX = minX + static_cast<float>(columns) * cellSize;
    const float maxZ = minZ + static_cast<float>(rows) * cellSize;
    if (x + radius < minX || x - radius > maxX || z + radius < minZ || z - radius > maxZ)
    {
        return;
    }

    const int firstColumn = clampColumn(x - radius);
    const int lastColumn = clampColumn(x + radius);
    const int firstRow = clampRow(z - radius);
    const int lastRow = clampRow(z + radius);
    for (int row = firstRow; row <= lastRow; ++row)
    {
        for (int column = firstColumn; column <= lastColumn; ++column)
        {
            const int cell = row * columns + column;
            const std::size_t bucket = static_cast<std::size_t>(bucketOf(cell));
            for (int k = bucketStart[bucket]; k < bucketStart[bucket + 1]; ++k)
            {
                // 같은 묶음에 섞인 다른 칸의 유닛은 거른다.
                if (cellOfItem[static_cast<std::size_t>(items[k])] == cell)
                {
                    out.push_back(items[k]);
                }
            }
        }
    }
}

int SpatialGrid::clampColumn(float x) const
{
    return std::clamp(static_cast<int>(std::floor((x - minX) / cellSize)), 0, columns - 1);
}

int SpatialGrid::clampRow(float z) const
{
    return std::clamp(static_cast<int>(std::floor((z - minZ) / cellSize)), 0, rows - 1);
}

int SpatialGrid::bucketOf(int cell) const
{
    return static_cast<int>((static_cast<std::uint32_t>(cell) * 2654435761u) >> (32 - GRID_BUCKET_BITS));
}
