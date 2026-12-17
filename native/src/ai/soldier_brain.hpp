#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "crowd_data.hpp"

// 병사 한 명의 판단: 공포, 정지 또는 도주, 엄호 재장전, 표적 선택, 사격.
// 능력치는 곁에 누가 있든 같다. 동료에게 들은 내용(scratch.board)만 판단을 바꾼다.
// 병사는 자기 상태(crowd.agent의 자기 칸)만 쓰고, 이웃의 것은 board로만 읽는다.
class SoldierBrain
{
public:
    void update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch, CombatRandom& random,
        bool hasAmmo, float delta, CombatReport& report);

private:
    // 공포를 갱신하고 지원을 요청한다. 가장 가까운 좀비 인덱스를 돌려준다(없으면 -1).
    int feelFear(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float delta);
    void chooseStance(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
        std::size_t soldier, int nearest);
    // 엄호를 요청하고, 이웃이 맡아 주면 재장전을 시작한다.
    bool tryCoveredReload(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier);
    int pickTarget(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float range,
        float& distance);
    void fire(CrowdData& crowd, const GroupData& groups, CombatRandom& random, std::size_t soldier, int target,
        float distance, float range, bool hasAmmo);

    // 믿을 수 있는 이웃이 이 좀비에게 곧 줄 거라고 말한 피해의 합. 이웃의 이웃(relay)까지 듣는다.
    float heardClaims(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
        std::uint32_t zombieUid) const;
    bool isLinkedTo(const CrowdData& crowd, std::size_t soldier, std::uint32_t uid) const;
    int indexOf(const CombatScratch& scratch, std::uint32_t uid) const;
    void clearIntent(CrowdData& crowd, std::size_t soldier);
    void followOrder(CrowdData& crowd, const GroupData& groups, std::size_t soldier);
    void goalOf(const CrowdData& crowd, const GroupData& groups, std::size_t soldier, float& goalX,
        float& goalZ) const;
    bool isMoving(const CrowdData& crowd, const GroupData& groups, std::size_t soldier) const;

    std::vector<int> nearby;
};
