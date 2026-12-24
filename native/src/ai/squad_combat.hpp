#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "combat_senses.hpp"
#include "horde_signals.hpp"
#include "soldier_brain.hpp"
#include "zombie_brain.hpp"

// 병사와 좀비의 전투를 한 단계 진행한다. 죽은 유닛은 hp가 0 이하로 남으며,
// 배열에서 지우는 일은 CrowdMover가 맡는다.
class SquadCombat
{
public:
    void setSeed(int seed);
    void update(CrowdData& crowd, const GroupData& groups, bool hasAmmo, float delta);

    // 다음 update에서 적용할 피해를 넣는다.
    void addStrike(const Strike& strike);

    int getDeaths(int group) const;
    int getShots(int group) const;
    int getKills(int group) const;
    const std::vector<float>& getShotEvents() const;
    const std::vector<float>& getShoutEvents() const;
    const std::vector<float>& getDeathEvents() const;
    // 병사 위치를 알고(보거나 듣거나 전해 받아) 움직이는 좀비 수
    int countAlertedZombies(const CrowdData& crowd) const;

private:
    void applyStrikes(CrowdData& crowd);
    void countDeaths(const CrowdData& crowd);
    bool hasGroup(int group) const;

    CombatSenses senses;
    HordeSignals horde;
    SoldierBrain soldiers;
    ZombieBrain zombies;
    CombatScratch scratch;
    CombatReport report;
    CombatRandom random;
    std::vector<Strike> strikes;
    std::vector<float> strikeSounds; // shotEvents와 같은 형식
};
