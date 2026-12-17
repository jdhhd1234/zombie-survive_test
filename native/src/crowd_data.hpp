#pragma once

#include <cstdint>
#include <vector>

// 0: 보병, 1: 공병, 2: 좀비, 3: 민간인
constexpr int UNIT_KIND_COUNT = 4;

// 개별 유닛 데이터. 모든 배열에서 같은 인덱스가 같은 유닛이다.
struct CrowdData
{
    std::vector<float> x;
    std::vector<float> z;
    std::vector<float> heading;
    std::vector<float> offsetX; // 무리 중심에서 이 유닛이 설 자리
    std::vector<float> offsetZ;
    std::vector<std::uint8_t> kind;
    std::vector<int> group;
};

// 무리 데이터. 무리 번호가 곧 인덱스다.
struct GroupData
{
    std::vector<float> targetX;
    std::vector<float> targetZ;
    std::vector<float> speed;
    std::vector<float> spacing;
    std::vector<std::uint8_t> scatter; // 1이면 대열 없이 흩어져 선다
};
