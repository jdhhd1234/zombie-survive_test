#pragma once

#include "map_data.hpp"
#include "map_grid.hpp"

#include <vector>

// 강과 못의 둘레로 물속인지 판정하고, 유닛을 막을 상자로 나눈다.
class WaterMap
{
public:
    // 물에 건물과 식생이 놓이지 않게 칠한다.
    void paint(MapGrid& grid, const std::vector<std::vector<MapPoint>>& water) const;
    // 길(다리)이 지나지 않는 물을 덮는 상자들. 하나에 가운데 x, z와 폭, 깊이
    std::vector<float> findBoxes(const MapGrid& grid, const std::vector<std::vector<MapPoint>>& water) const;

private:
    bool contains(const std::vector<MapPoint>& shore, float x, float z) const;
    MapRect bounds(const std::vector<MapPoint>& shore) const;
};
