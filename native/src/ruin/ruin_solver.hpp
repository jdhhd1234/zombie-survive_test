#pragma once

#include "ruin_data.hpp"

#include <vector>

// 부재마다 둔 내구도 변수를 폭발과 피로로 줄이고, 받침을 잃은 부재를 찾는다.
// 하중은 위층에서 아래층으로 흐르고, 기둥이 끊기면 보를 타고 이웃 기둥으로 옮겨 간다.
class RuinSolver
{
public:
    // 멀쩡한 건물에서 기둥마다 지는 하중을 재 둔다.
    void measure(RuinModel& model) const;
    void begin(const RuinModel& model, RuinBody& body, int modelIndex) const;
    // (x, y, z)는 세계 좌표의 폭발 지점이다. 폭발에 바로 부서진 부재를 released에 더한다.
    void hit(const RuinModel& model, RuinSite& site, const godot::Vector3& at, float radius, float damage,
        std::vector<RuinRelease>& released) const;
    // 받침과 하중을 다시 계산하고 delta만큼 피로를 쌓는다. 피로가 더 쌓이지 않으면 body.stressed를 끈다.
    void step(const RuinModel& model, RuinBody& body, float delta, std::vector<RuinRelease>& released) const;
    // 남은 구조의 비율. 1이면 멀쩡하다. 내구도로 줄여 세면 금 간 것도 반영된다.
    float remaining(const RuinModel& model, const RuinBody& body, bool countWear) const;
    // 바닥 상자까지의 거리. 안이면 0
    float distanceTo(const RuinSite& site, float x, float z) const;

private:
    void findSupport(const RuinFrame& frame, RuinBody& body, std::vector<RuinRelease>& released) const;
    void checkElement(const RuinFrame& frame, RuinBody& body, int element, std::vector<RuinRelease>& released) const;
    // 절점마다 걸리는 하중
    std::vector<float> carry(const RuinFrame& frame, const RuinBody& body) const;
    bool tire(const RuinFrame& frame, RuinBody& body, const std::vector<float>& loads, float delta) const;
    void release(RuinBody& body, int element, std::uint8_t kind, const godot::Vector3& origin,
        std::vector<RuinRelease>& released) const;
    // 절점에서 기둥이 받치는 이웃 절점으로 이어진 보들. 없는 자리는 -1
    std::array<int, RUIN_SIDES> findBridges(const RuinFrame& frame, const RuinBody& body, int node) const;
    int otherEnd(const RuinElement& beam, int node) const;
    bool isStanding(const RuinBody& body, int element) const;
    int nodesPerStorey(const RuinFrame& frame) const;
    float jitter(int element) const;
};
