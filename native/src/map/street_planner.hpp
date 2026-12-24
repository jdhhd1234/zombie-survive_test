#pragma once

#include "map_data.hpp"
#include "map_random.hpp"

#include <vector>

// 도시를 길로 나눠 블록을 만든다. 큰길, 철도, 동네길 순서로 잘라 내려가므로
// 텍사스 교외처럼 삼거리가 많고, 시내에서는 자르는 자리를 맞춰 바둑판이 된다.
class StreetPlanner
{
public:
    StreetPlanner(std::uint64_t seed, const MapRect& city, const MapRules& rules);

    // plan의 시내, 철도, 구역 anchor를 읽고 길과 블록, 구역 자리를 채운다.
    void build(MapPlan& plan);

private:
    void splitArterials(MapPlan& plan, const MapBlock& half);
    void split(MapPlan& plan, const MapBlock& block, int depth);
    void finishBlock(MapPlan& plan, MapBlock block);
    void addCulDeSac(MapPlan& plan, const MapBlock& block);
    void addRoad(MapPlan& plan, MapPoint from, MapPoint to, int rank);
    // 블록을 at에서 자른다. vertical이면 남북으로 난 길이다.
    void cut(MapPlan& plan, const MapBlock& block, bool vertical, float at, int rank, MapBlock& first,
        MapBlock& second);
    // 자를 자리를 찾는다. 없으면 false
    bool findCut(const MapPlan& plan, const MapBlock& block, bool vertical, float least, float width, bool downtown,
        float& at);
    bool contains(const MapRect& rect, const MapPoint& point) const;
    bool clearOfSites(const MapPlan& plan, const MapRect& rect, bool vertical, float at, float width) const;
    int useAt(const MapPlan& plan, const MapRect& rect) const;
    int siteIn(const MapPlan& plan, const MapRect& rect) const;

    MapRandom random;
    MapNoise noise;
    MapRect city;
    MapRules rules;
    std::vector<float> cutsX;
    std::vector<float> cutsZ;
};
