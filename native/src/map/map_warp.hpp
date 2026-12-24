#pragma once

#include "map_data.hpp"
#include "map_random.hpp"

#include <vector>

// 바둑판으로 짠 도로망을 부드럽게 휘어 놓는다.
// 구역, 시내, 큰길은 곧게 두고 주택가로 갈수록 많이 휜다.
class MapWarp
{
public:
    MapWarp(std::uint32_t seed, const MapRect& city, const MapPlan& plan, float size);

    MapPoint apply(const MapPoint& point) const;
    // point에서 (dirX, dirZ)로 가는 길이 휜 뒤에 향하는 방향의 yaw
    float yawAlong(const MapPoint& point, float dirX, float dirZ) const;

private:
    float distanceTo(const MapRect& rect, const MapPoint& point) const;

    MapNoise noise;
    MapRect city;
    float size;
    std::vector<MapRect> straight;
};
