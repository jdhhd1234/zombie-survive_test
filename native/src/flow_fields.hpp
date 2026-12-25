#pragma once

#include "flow_data.hpp"
#include "nav_world.hpp"

#include <cstddef>
#include <cstdint>
#include <vector>

constexpr int FLOW_FOUND = 0;   // 다음에 갈 점을 찾았다
constexpr int FLOW_PENDING = 1; // 아직 계산 중이다. 다음 단계에 다시 묻는다
constexpr int FLOW_NONE = 2;    // 너무 멀거나 목적지 바로 앞이다. 직접 길을 찾아야 한다

// 가까운 목적지로 가는 좀비들이 길 계산 한 번을 나눠 쓴다.
class FlowFields
{
public:
    // 이동 단계마다 한 번 부른다. 지형이 바뀌었으면 지도를 모두 버린다.
    void begin(const NavWorld& nav);
    // (x, z)에서 goal로 갈 때 바로 걸어갈 수 있는 다음 점. FLOW_FOUND일 때만 out을 채운다.
    int aim(const NavWorld& nav, float x, float z, float goalX, float goalZ, float& outX, float& outZ);

private:
    // 이 목적지에 쓸 지도의 번호. 없으면 만들고, 만들 자리가 없으면 -1
    int findField(const NavWorld& nav, float goalX, float goalZ);
    void open(const NavWorld& nav, FlowField& field, float goalX, float goalZ);
    // cell의 비용이 정해질 때까지 퍼뜨린다. 이번 단계의 몫을 다 쓰면 false
    bool reach(const NavWorld& nav, FlowField& field, int cell);
    void expand(const NavWorld& nav, FlowField& field, int cell);
    int localCell(const FlowField& field, float x, float z) const;
    float cellX(const FlowField& field, int cell) const;
    float cellZ(const FlowField& field, int cell) const;

    std::vector<FlowField> fields;
    std::vector<int> trail;
    std::uint32_t step = 0;
    std::uint32_t revision = 0;
    int budget = 0;
};
