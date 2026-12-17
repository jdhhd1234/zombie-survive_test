#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "crowd_data.hpp"
#include "squad_tactics.hpp"
#include "tactics_data.hpp"

// 병사 한 명의 상태 머신과 사격.
// 상태: 전진, 자리에서 사격, 물러나며 사격, 재장전, 후퇴, 부상, 무너짐(SOLDIER_*).
// 자리는 분대가 맡긴 역할과 기준점으로 병사가 스스로 계산한다.
// 표적은 자기 기억에서 점수(신뢰도 x 3 - 거리 x 0.045 + 보정)가 가장 높은 좀비다.
class SoldierBrain
{
public:
    void update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
        const std::vector<SquadState>& squads, const SquadTactics& tactics, CombatRandom& random, bool hasAmmo,
        float delta, CombatReport& report);

private:
    // 지금 보이는 가장 가까운 좀비. 없으면 -1
    int nearestVisible(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
        float& distance) const;
    void move(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch, const SquadState& squad,
        const SquadTactics& tactics, std::size_t soldier, bool& moving);
    void flee(CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad, std::size_t soldier);
    // 가장 점수가 높은 기억 슬롯. 없으면 -1
    int pickTarget(const CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad,
        std::size_t soldier, float range) const;
    void fire(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch, CombatRandom& random,
        std::size_t soldier, std::size_t slot, float range, bool hasAmmo, bool moving);
    float confidence(const AgentData& agent, std::size_t slot) const;
    int indexOf(const CombatScratch& scratch, std::uint32_t uid) const;
    void moveTo(CrowdData& crowd, std::size_t soldier, float x, float z, float speed);
};
