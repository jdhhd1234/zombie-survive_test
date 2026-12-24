#pragma once

#include "ruin_data.hpp"

// 폴리곤마다 내구도 변수를 두고 피해와 피로로 줄인다. 0이 된 폴리곤은 떨어진다.
class RuinSolver
{
public:
    void begin(const RuinModel& model, RuinBody& body, int modelIndex) const;
    // (x, y, z)는 세계 좌표의 폭발 지점이다. 상태가 바뀌었으면 true
    bool hit(const RuinModel& model, RuinSite& site, float x, float y, float z, float radius, float damage,
        float clock) const;
    // 피로를 번지게 하고, 한계를 넘으면 건물을 무너뜨린다. 상태가 바뀌었으면 true
    bool step(const RuinModel& model, RuinSite& site, float clock, float delta) const;
    // 받치는 폴리곤 가운데 부서진 비율
    float brokenShare(const RuinModel& model, const RuinBody& body) const;
    // 바닥 상자 밖이면 0, 안이면 가장 가까운 벽까지의 거리
    float depthInside(const RuinSite& site, float x, float z) const;
    // 바닥 상자까지의 거리. 안이면 0
    float distanceTo(const RuinSite& site, float x, float z) const;

private:
    void weaken(const RuinModel& model, RuinBody& body, std::size_t triangle, float loss, float clock) const;
    void collapse(const RuinModel& model, RuinBody& body, float clock) const;
    float jitter(std::size_t triangle) const;
};
