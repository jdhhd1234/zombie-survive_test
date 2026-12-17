#pragma once

#include <cstdint>
#include <vector>

constexpr std::uint8_t MISSION_ADVANCE = 0; // 플레이어가 찍은 지점으로 간다
constexpr std::uint8_t MISSION_HOLD = 1;    // 그 자리에서 벌려 서서 싸운다
constexpr std::uint8_t MISSION_WITHDRAW = 2; // 위협 반대쪽으로 물러난다

// 분대 지휘 AI의 상태. 무리 번호가 곧 인덱스다.
struct CommandData
{
    std::vector<std::uint8_t> mission;
    std::vector<std::uint32_t> orderId;
    std::vector<std::uint32_t> missionOrderId; // 임무나 임무 지점이 마지막으로 바뀐 명령 번호
    std::vector<float> pointX; // 지금 명령의 임무 지점
    std::vector<float> pointZ;
    std::vector<float> scale;
    std::vector<float> depth;
    std::vector<float> bearing;
    std::vector<float> missionTime;  // 지금 임무를 시작한 뒤 지난 시간
    std::vector<float> decisionTimer; // 다음 판단까지 남은 시간
    std::vector<float> recentLosses;  // 최근 전사자 수(시간이 지나면 줄어든다)
    std::vector<int> known;           // 마지막 판단에서 아는 좀비 수
    std::vector<float> reach;         // 지금 임무를 전해 받은 병사 비율
};

// 지휘 AI가 무전망으로 받은 보고를 모은 그림. 한 판단 동안만 쓴다.
struct CommandPicture
{
    int netSize;   // 무전기 병사와 이어진 병사 수
    float centerX; // 그 병사들의 중심
    float centerZ;
    int known;     // 그 병사들이 아는 좀비 중 COMMAND_SIGHT 안의 수
    float bearing; // 그 좀비들 중심의 방향
    float front;     // 분대 중심에서 위협 쪽으로 가장 앞선 병사까지
    float frontSlot; // 대열 자리(offset) 중 위협 쪽으로 가장 앞선 값
};
