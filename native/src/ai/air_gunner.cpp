#include "air_gunner.hpp"

#include <algorithm>
#include <cmath>

AirTargets AirGunner::pick(const CrowdData& crowd, float x, float z, float heading, float arc, float range)
{
    AirTargets result;
    const int side = static_cast<int>(std::ceil(range * 2.0f / CLUSTER_CELL)) + 1;
    counts.assign(side * side, 0);
    sumX.assign(side * side, 0.0f);
    sumZ.assign(side * side, 0.0f);
    const float aheadX = std::sin(heading);
    const float aheadZ = std::cos(heading);
    const float minCos = std::cos(arc);
    float best = range * range;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (!KIND_IS_ZOMBIE[crowd.kind[i]] || crowd.agent.hp[i] <= 0.0f)
        {
            continue;
        }
        const float dx = crowd.x[i] - x;
        const float dz = crowd.z[i] - z;
        const float square = dx * dx + dz * dz;
        if (square > range * range || dx * aheadX + dz * aheadZ < minCos * std::sqrt(square))
        {
            continue;
        }
        if (square <= best)
        {
            best = square;
            result.nearestX = crowd.x[i];
            result.nearestZ = crowd.z[i];
            result.nearestGap = std::sqrt(square);
        }
        const int column = std::clamp(static_cast<int>((dx + range) / CLUSTER_CELL), 0, side - 1);
        const int row = std::clamp(static_cast<int>((dz + range) / CLUSTER_CELL), 0, side - 1);
        const int cell = row * side + column;
        ++counts[cell];
        sumX[cell] += crowd.x[i];
        sumZ[cell] += crowd.z[i];
    }
    const auto densest = std::max_element(counts.begin(), counts.end());
    if (densest != counts.end() && *densest > 0)
    {
        const std::size_t cell = densest - counts.begin();
        result.clusterCount = *densest;
        result.clusterX = sumX[cell] / static_cast<float>(*densest);
        result.clusterZ = sumZ[cell] / static_cast<float>(*densest);
    }
    return result;
}
