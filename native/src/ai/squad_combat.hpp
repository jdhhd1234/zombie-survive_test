#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "combat_senses.hpp"
#include "soldier_brain.hpp"
#include "soldier_morale.hpp"
#include "soldier_senses.hpp"
#include "squad_radio.hpp"
#include "squad_tactics.hpp"
#include "tactics_data.hpp"
#include "zombie_brain.hpp"

// 병사와 좀비의 전투를 한 단계 진행한다. 죽은 유닛은 hp가 0 이하로 남으며,
// 배열에서 지우는 일은 CrowdMover가 맡는다.
//
// 흐름: 플레이어 명령 → 분대(작전 상태, 역할) → 병사(상태 머신, 표적) → 움직임과 사격
//       병사 감지 → 분대 접촉 보고(무전 지연) → 분대 판단
class SquadCombat
{
public:
    void setSeed(int seed);
    // 끄면 병사의 보고가 분대에 닿지 않는다. 분대는 접촉을 모르고, 병사는 자기 눈만 믿는다.
    void setRadioEnabled(bool enabled);
    // 끄면 분대가 작전 상태를 바꾸지 않는다. 병사는 명령 지점으로 가면서 각자 싸운다.
    void setTacticsEnabled(bool enabled);
    // 플레이어 명령. radius가 0보다 크면 그 지역을 확보하고, 아니면 그 지점으로 이동한다.
    void brief(CrowdData& crowd, int group, float x, float z, float radius);
    void update(CrowdData& crowd, const GroupData& groups, const NavWorld& nav, bool hasAmmo, float delta);
    // 무리 전체가 병사의 존재를 알아채고 찾아 나선다.
    void alertGroup(CrowdData& crowd, int group);

    int getDeaths(int group) const;
    int getShots(int group) const;
    int getBroken(int group) const;
    int getContacts(int group) const; // 분대가 아는 좀비 수
    int getTactic(int group) const;   // SQUAD_*
    int getPhase(int group) const;    // PHASE_*

private:
    void ensureSquads(std::size_t groupCount);
    void buildRoster(const CrowdData& crowd, std::size_t groupCount);
    void resetReport(std::size_t groupCount);
    void countDeaths(CrowdData& crowd);
    void countMembers(const CrowdData& crowd);
    // 명령과 지원 요청 시계를 돌리고, 처음 접촉한 소대의 조장이 무전으로 지원을 요청한다.
    void callForSupport(CrowdData& crowd, float delta);
    bool hasGroup(int group) const;
    bool hasSquad(int group) const;

    CombatSenses senses;
    SquadRadio radio;
    SoldierSenses soldierSenses;
    SquadTactics tactics;
    SoldierMorale morale;
    FireTeams teams;
    SoldierBrain soldiers;
    ZombieBrain zombies;
    std::vector<SquadState> squads;
    CombatScratch scratch;
    CombatReport report;
    CombatRandom random;
};
