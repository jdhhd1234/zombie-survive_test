#pragma once

#include "nav_data.hpp"

#include <array>
#include <cstdint>
#include <vector>

constexpr int FLOW_SPAN = 256; // 흐름장 한 변의 칸 수. 목적지에서 사방 256m까지 덮는다
constexpr int FLOW_STRAIGHT = 10;
constexpr int FLOW_DIAGONAL = 14;
// 막힌 칸에 더하는 비용. 얇은 벽도 200m를 돌아가는 것보다 비싸다. 벽에 낀 좀비가 나올 수는 있다.
constexpr int FLOW_BLOCKED = 100 * FLOW_STRAIGHT;
// 한 걸음의 최대 비용보다 하나 많으면 거리 순서대로 돌려 쓸 수 있다.
constexpr int FLOW_BUCKETS = FLOW_DIAGONAL + FLOW_BLOCKED + 1;
constexpr int FLOW_UNKNOWN = 0x7fffffff;

// 목적지 하나로 가는 길을 칸마다 적어 둔 지도. 같은 곳으로 가는 좀비가 모두 함께 쓴다.
// 목적지에서 바깥으로 퍼져 나가며, 필요한 칸까지만 계산하고 나중에 이어서 한다.
struct FlowField
{
    float goalX = 0.0f;
    float goalZ = 0.0f;
    int left = 0; // 덮는 범위의 첫 칸(길찾기 격자 좌표)
    int top = 0;
    std::vector<int> cost;  // 목적지까지의 비용
    std::vector<int> next;  // 목적지 쪽 옆 칸(범위 안의 번호). 목적지는 자기 자신
    std::array<std::vector<int>, FLOW_BUCKETS> open; // 비용별로 나눈 다음 차례
    int waiting = 0;        // open에 남은 수
    int reached = 0;        // 이 비용 이하는 계산이 끝났다
    std::uint32_t usedAt = 0;
};
