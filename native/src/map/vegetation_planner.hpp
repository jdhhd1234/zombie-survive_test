#pragma once

#include "map_placer.hpp"
#include "map_random.hpp"

// 숲 무늬를 따라 나무, 덤불, 풀을 뿌린다. 무엇이 자랄지는 habitats 표가 정한다.
class VegetationPlanner
{
public:
    VegetationPlanner(std::uint64_t seed, const MapNoise& noise, const MapRules& rules,
        const std::vector<MapChoices>& habitats);

    void build(MapCanvas& canvas, const MapPlan& plan);

private:
    void plantTrees(MapCanvas& canvas, const MapPlan& plan);
    void plantUndergrowth(MapCanvas& canvas, const MapPlan& plan);
    int pickTree(const MapPoint& at, int use, bool creekside);
    int pickFrom(int habitat);
    bool isWild(int use) const;
    bool nearCreek(const MapPlan& plan, const MapPoint& at) const;
    bool inSite(const MapPlan& plan, const MapPoint& at) const;

    MapRandom random;
    MapNoise noise;
    MapRules rules;
    std::vector<MapChoices> habitats; // HABITAT_* 순서
    MapPlacer placer;
};
