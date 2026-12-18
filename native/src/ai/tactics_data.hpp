#pragma once

#include <cstdint>
#include <vector>

// 병사 상태
constexpr std::uint8_t SOLDIER_ADVANCE = 0;     // 받은 자리로 가면서 쏜다
constexpr std::uint8_t SOLDIER_IN_POSITION = 1; // 자리에 서서 쏜다
constexpr std::uint8_t SOLDIER_REPOSITION = 2;  // 너무 가까운 좀비에게서 물러나며 쏜다
constexpr std::uint8_t SOLDIER_RELOAD = 3;
constexpr std::uint8_t SOLDIER_RETREAT = 4;     // 분대를 따라 물러난다
constexpr std::uint8_t SOLDIER_WOUNDED = 5;     // 크게 다쳐 대열 안쪽으로 물러난다
constexpr std::uint8_t SOLDIER_BROKEN = 6;      // 무너져 달아난다
constexpr std::uint8_t SOLDIER_ALERT = 7;       // 감지: 방금 좀비를 보고 움찔하며 총을 겨눈다
constexpr std::uint8_t SOLDIER_SEARCH = 8;      // 탐색: 보이지 않게 된 좀비를 두리번거리며 찾는다
constexpr std::uint8_t SOLDIER_TAKE_COVER = 9;  // 엄폐: 가까운 엄폐물로 뛰어간다
constexpr std::uint8_t SOLDIER_IN_COVER = 10;   // 엄폐물 뒤에 웅크려 쏜다
constexpr std::uint8_t SOLDIER_RADIO = 11;      // 지원: 무전으로 주변 분대에 지원을 요청한다
constexpr std::uint8_t SOLDIER_LISTEN = 12;     // 명령 수행: 무전으로 새 명령을 듣는다
constexpr std::uint8_t SOLDIER_BANDAGE = 13;    // 지원: 다친 조원에게 붕대를 감는다
constexpr std::uint8_t SOLDIER_TREATED = 14;    // 앉아서 치료받는다

// 분대 작전 상태
constexpr std::uint8_t SQUAD_ADVANCE = 0; // 접촉이 없다. 명령 지점으로 간다
constexpr std::uint8_t SQUAD_FIX = 1;     // 멈춰 횡대로 벌려 서서 화력으로 붙잡는다
constexpr std::uint8_t SQUAD_FLANK = 2;   // 화력조가 붙잡는 동안 기동조가 옆으로 돌아 십자 사격을 만든다
constexpr std::uint8_t SQUAD_ASSAULT = 3; // 남은 좀비가 적다. 다가가서 정리한다
constexpr std::uint8_t SQUAD_RECOVER = 4; // 무너지거나 많이 잃었다. 물러나 다시 모인다

// 병사 역할
constexpr std::uint8_t ROLE_FOLLOW = 0;
constexpr std::uint8_t ROLE_BASE_OF_FIRE = 1;
constexpr std::uint8_t ROLE_MANOEUVRE = 2;

// 플레이어 명령
constexpr std::uint8_t ORDER_MOVE = 0;   // 지점으로 이동
constexpr std::uint8_t ORDER_SECURE = 1; // 지역 확보

// 명령 진행 단계
constexpr std::uint8_t PHASE_ADVANCE = 0; // 목표로 간다
constexpr std::uint8_t PHASE_TAKE = 1;    // 목표 지역에서 싸운다
constexpr std::uint8_t PHASE_CLEAR = 2;   // 조용해지면 지역을 돌며 남은 좀비를 찾는다
constexpr std::uint8_t PHASE_HOLD = 3;    // 다 돌았다. 목표 지점을 지킨다
constexpr std::uint8_t PHASE_DONE = 4;    // 이동 명령을 마쳤다

// 분대가 아는 좀비 하나
struct SquadContact
{
    std::uint32_t uid;
    float x;
    float z;
    float age; // 보고된 관측 뒤 지난 시간
};

// 무전으로 가는 중인 접촉 보고
struct PendingReport
{
    std::uint32_t uid;
    float x;
    float z;
    float delay;
};

// 분대 하나의 상태. 무리 번호가 곧 인덱스다(좀비와 민간인 무리 칸은 쓰지 않는다).
struct SquadState
{
    // 분대가 공유하는 접촉. 병사의 보고가 무전 지연 뒤에 들어온다.
    std::vector<SquadContact> contacts;
    std::vector<PendingReport> pending;
    std::uint32_t focusUid = 0; // 분대 집중 표적

    // 작전
    std::uint8_t op = SQUAD_ADVANCE;
    float opTime = 0.0f;
    float thinkTimer = 0.0f;
    bool flanked = false;  // 이번 교전에서 이미 측면 기동을 했다
    float baseX = 0.0f;    // 횡대 기준점
    float baseZ = 0.0f;
    float bearing = 0.0f;  // 위협 방향(heading 각도)
    float scale = 1.0f;    // 대열 옆 간격 배율
    float depth = 1.0f;    // 횡대 앞뒤 간격 배율
    float flankX = 0.0f;   // 기동조가 늘어설 시작점
    float flankZ = 0.0f;
    float flankSide = 1.0f; // 1이면 오른쪽, -1이면 왼쪽
    float pointX = 0.0f;   // 따라가는 병사가 향하는 지점(전진: 명령 지점, 돌격: 위협, 수습: 집결점)
    float pointZ = 0.0f;
    float recentLosses = 0.0f;
    float centerX = 0.0f;   // 마지막으로 본 분대 중심
    float centerZ = 0.0f;

    // 플레이어 명령
    bool briefed = false;
    std::uint8_t order = ORDER_MOVE;
    std::uint8_t phase = PHASE_DONE;
    float objX = 0.0f;
    float objZ = 0.0f;
    float radius = 0.0f;
    int sweep = 0;       // 소탕에서 다음에 갈 지점 번호
    float quiet = 0.0f;  // 접촉 없이 지난 시간
    float goalX = 0.0f;  // 분대가 지금 가려는 지점
    float goalZ = 0.0f;

    // 명령 수행과 지원 요청
    float orderAge = 1000.0f; // 마지막 명령을 받은 뒤 지난 시간. 조장이 무전을 듣는 동안 조원은 기다린다
    float callAge = 1000.0f;  // 마지막 지원 요청 뒤 지난 시간
    bool hadContacts = false; // 지난 판단에 접촉이 있었다
};

// 조(8명)의 이동 계획. 소대(무리)가 받은 지점을 조마다 나눠 맡는다.
struct TeamPlan
{
    int leader = -1;      // 조장 인덱스
    int members = 0;
    float goalX = 0.0f;   // 조장이 갈 지점
    float goalZ = 0.0f;
    float facing = 0.0f;  // 조가 도착해서 바라볼 방향(heading)
};

// 분대가 아는 것으로 그린 상황. 분대 판단 때마다 새로 만든다.
struct SquadPicture
{
    int members = 0;
    int fighters = 0; // 무너지지도 크게 다치지도 않은 병사
    int broken = 0;
    int wounded = 0;
    float centerX = 0.0f;
    float centerZ = 0.0f;
    int known = 0;     // 분대 중심 근처에서 아는 좀비 수
    float threatX = 0.0f;
    float threatZ = 0.0f;
    float nearest = 0.0f; // 가장 가까운 아는 좀비까지 거리(분대 중심 기준)
    float bearing = 0.0f;
    float lateral = 0.0f; // 아는 좀비들이 분대 오른쪽(+)과 왼쪽(-) 중 어디에 많은지
    float front = 0.0f;   // 위협 쪽으로 가장 앞선 병사
    float frontSlot = 0.0f; // 위협 쪽으로 가장 앞선 대열 자리
};
