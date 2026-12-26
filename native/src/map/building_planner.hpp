#pragma once

#include "map_placer.hpp"
#include "map_random.hpp"
#include "map_warp.hpp"

// 블록에 건물을 겹치지 않게 채운다. 어떤 건물을 세울지는 부르는 쪽이 정한다.
class BuildingPlanner
{
public:
    explicit BuildingPlanner(std::uint64_t seed);

    // 블록의 한 변(북, 동, 남, 서)을 따라 길을 보고 늘어세운다.
    // 세운 건물의 바닥 중심과 yaw를 돌려준다.
    std::vector<MapPlacement> lineEdge(MapCanvas& canvas, const MapBlock& block, const MapWarp& warp, int edge,
        const UseRule& rule, float alley, const MapChoices& choices);
    // 블록 안쪽 빈자리를 채운다.
    // 실제 길의 양쪽을 따라 땅의 용도에 맞는 건물을 세운다. choices는 용도마다 하나다.
    // share는 용도의 lotChance에 곱하고, depth만큼 길에서 더 물러나 뒷줄을 세운다.
    std::vector<MapPlacement> lineRoad(MapCanvas& canvas, const MapRoad& road, const MapRules& rules,
        const std::vector<MapChoices>& choices, float share, float depth);
    void fillInside(MapCanvas& canvas, const MapBlock& block, const MapWarp& warp, const UseRule& rule, float alley,
        const MapChoices& choices);

private:
    MapRandom random;
    MapPlacer placer;
};
