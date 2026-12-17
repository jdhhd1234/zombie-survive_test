#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "combat_senses.hpp"
#include "soldier_brain.hpp"
#include "zombie_brain.hpp"

// 병사와 좀비의 개별 전투를 한 단계 진행한다. 죽은 유닛은 hp가 0 이하로 남으며,
// 배열에서 지우는 일은 CrowdMover가 맡는다.
class SquadCombat
{
public:
    void setSeed(int seed);
    void update(CrowdData& crowd, const GroupData& groups, bool hasAmmo, float delta);
    // 무리 전체가 병사의 존재를 알아채고 찾아 나선다.
    void alertGroup(CrowdData& crowd, int group);

    int getDeaths(int group) const;
    int getShots(int group) const;
    float getCohesion(int group) const;
    int getPanicking(int group) const;

private:
    void resetReport(std::size_t groupCount);
    void countDeaths(CrowdData& crowd);
    bool hasGroup(int group) const;

    CombatSenses senses;
    SoldierBrain soldiers;
    ZombieBrain zombies;
    CombatScratch scratch;
    CombatReport report;
    CombatRandom random;
};
