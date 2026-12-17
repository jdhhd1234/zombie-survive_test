#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "combat_senses.hpp"
#include "link_network.hpp"
#include "message_relay.hpp"
#include "soldier_brain.hpp"
#include "squad_commander.hpp"
#include "zombie_brain.hpp"

// 병사와 좀비의 개별 전투를 한 단계 진행한다. 죽은 유닛은 hp가 0 이하로 남으며,
// 배열에서 지우는 일은 CrowdMover가 맡는다.
class SquadCombat
{
public:
    void setSeed(int seed);
    // 끄면 병사 사이의 연결과 무전이 모두 끊긴다. 연결망의 효과를 비교할 때 쓴다.
    void setNetworkEnabled(bool enabled);
    // 끄면 분대 지휘 AI가 판단하지 않는다. 병사는 플레이어 명령(브리핑)만 따른다.
    void setCommandEnabled(bool enabled);
    // 플레이어가 무리에 새 목표를 줬다.
    void brief(CrowdData& crowd, const GroupData& groups, int group);
    void update(CrowdData& crowd, const GroupData& groups, bool hasAmmo, float delta);
    // 무리 전체가 병사의 존재를 알아채고 찾아 나선다.
    void alertGroup(CrowdData& crowd, int group);

    int getDeaths(int group) const;
    int getShots(int group) const;
    float getLinks(int group) const;     // 병사 한 명의 평균 연결 수
    int getNetworks(int group) const;    // 분대원이 나뉘어 있는 연결망 수
    bool getHasRadio(int group) const;
    float getKnowledge(int group) const; // 병사 한 명이 아는 좀비 수의 평균
    int getPanicking(int group) const;
    int getMission(int group) const;
    float getOrderReach(int group) const; // 최신 지휘 명령을 받은 병사 비율

private:
    void resetReport(std::size_t groupCount);
    void countDeaths(CrowdData& crowd);
    float perMember(const std::vector<int>& sums, int group) const;
    bool hasGroup(int group) const;

    CombatSenses senses;
    LinkNetwork network;
    MessageRelay relay;
    SquadCommander commander;
    SoldierBrain soldiers;
    ZombieBrain zombies;
    CombatScratch scratch;
    CombatReport report;
    CombatRandom random;
    std::uint32_t newsCounter = 0;
};
