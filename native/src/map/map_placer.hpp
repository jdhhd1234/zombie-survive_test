#pragma once

#include "ground_map.hpp"
#include "map_data.hpp"
#include "map_grid.hpp"

#include <vector>

// 생성 단계들이 함께 채워 가는 맵
struct MapCanvas
{
    MapGrid grid;
    GroundMap ground;
    std::vector<MapPlacement> placements;
    std::vector<MapFootprint> footprints; // 모델 번호 순서
};

// 겹치지 않을 때만 모델을 놓는다.
class MapPlacer
{
public:
    // 바닥 중심을 center에 맞춘 상자
    MapBox boxOf(const MapCanvas& canvas, int model, const MapPoint& center, float yaw) const;
    // 바닥이 forbidden 표시에 걸치거나 gap 안에 다른 물체가 있으면 놓지 않고 false
    bool place(MapCanvas& canvas, int model, const MapPoint& center, float yaw, float gap,
        std::uint8_t forbidden) const;
    // 겹침을 보지 않고 놓는다. 자리도 차지하지 않는다.
    void add(MapCanvas& canvas, int model, const MapPoint& center, float yaw, float scale) const;
};
