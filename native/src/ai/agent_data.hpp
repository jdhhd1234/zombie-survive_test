#pragma once

#include <cstdint>
#include <vector>

// 한 병사가 동시에 대화할 수 있는 상대 수(주의력의 한계)
constexpr int LINK_SLOTS = 4;
// 한 병사가 기억하는 좀비 위치 수
constexpr int CONTACT_SLOTS = 6;
// 이웃에게서 듣고 다시 전하는 사격 의도 수
constexpr int RELAY_SLOTS = LINK_SLOTS;

constexpr std::uint32_t NO_UID = 0;

// 유닛별 AI 상태. CrowdData와 같은 인덱스를 쓴다.
// 슬롯이 여러 개인 값은 [유닛 * 슬롯 수 + 슬롯] 위치에 있다.
// 병사는 이 상태를 자기 것만 바꾸고, 남의 것은 지난 단계에 보낸 내용(메시지)으로만 읽는다.
struct AgentData
{
    // 유닛이 사라져도 다시 쓰이지 않는 번호. 메시지는 인덱스 대신 이 번호로 상대를 가리킨다.
    std::vector<std::uint32_t> uid;

    // 전투 상태
    std::vector<float> hp;
    std::vector<float> cooldown; // 다음 사격 또는 공격까지 남은 시간
    std::vector<float> reload;   // 재장전이 끝나기까지 남은 시간
    std::vector<int> rounds;     // 탄창에 남은 탄
    std::vector<float> stress;   // 병사의 공포. 공황 기준을 넘으면 말을 멈추고 도망친다
    std::vector<float> stagger;  // 좀비가 총에 맞고 비틀거리는 남은 시간
    std::vector<std::uint8_t> panic;
    std::vector<std::uint8_t> aggro; // 1이면 병사를 발견한 좀비

    // 연결: 대화하는 상대의 uid. 연결은 항상 양쪽에 함께 있다.
    std::vector<std::uint32_t> linkUid;
    std::vector<float> linkAge; // 연결된 뒤 지난 시간. 오래될수록 서로 믿고 협조한다
    std::vector<std::uint8_t> radio; // 1이면 무전기를 가진 병사

    // 아는 좀비: 직접 봤거나 동료에게 들은 위치
    std::vector<std::uint32_t> contactUid;
    std::vector<float> contactX;
    std::vector<float> contactZ;
    std::vector<float> contactAge;           // 그 위치를 확인한 뒤 지난 시간
    std::vector<std::uint8_t> contactHops;   // 0이면 직접 봤다

    // 사격 의도: "내가 이 좀비를 맡는다"
    std::vector<std::uint32_t> intentUid;
    std::vector<float> intentDamage; // 곧 줄 것으로 예상하는 피해
    std::vector<std::uint32_t> relaySource; // 이웃에게 들은 의도의 주인
    std::vector<std::uint32_t> relayUid;
    std::vector<float> relayDamage;

    // 지원 요청: 좀비에게 붙잡힌 병사의 위치. hops가 0이면 요청이 없다
    std::vector<float> helpX;
    std::vector<float> helpZ;
    std::vector<std::uint8_t> helpHops;

    // 엄호: 재장전하려는 병사가 요청하고, 이웃 한 명이 맡는다
    std::vector<std::uint8_t> wantCover;
    std::vector<std::uint32_t> coverFor;

    // 전사 소식: 번호가 클수록 새 소식이다
    std::vector<std::uint32_t> newsId;
    std::vector<std::uint8_t> newsHops;

    // 지휘 명령: 이 병사가 마지막으로 받은 분대 지휘 AI의 명령. 번호가 클수록 새 명령이다.
    // 받지 못한 병사는 옛 명령대로 움직인다.
    std::vector<std::uint32_t> orderId;
    std::vector<std::uint8_t> orderMission;
    std::vector<float> orderX;      // 임무 지점. 병사는 여기에 자기 대열 자리를 더한 곳으로 간다
    std::vector<float> orderZ;
    std::vector<float> orderScale;  // 대열 옆 간격 배율. 교전 중에는 벌려 선다
    std::vector<float> orderDepth;  // 정지 임무에서 대열 앞뒤 간격 배율
    std::vector<float> orderBearing; // 위협 방향(heading 각도). 정지 임무의 횡대 방향을 정한다
};
