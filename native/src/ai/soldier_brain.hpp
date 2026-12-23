#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "crowd_data.hpp"

// 병사: 플레이어의 이동 명령이 먼저다. 이동 중에는 앞쪽 좀비만 걸으면서 쏜다.
// 명령을 마치면 사거리 안에 좀비가 있으면 멈춰서 가장 가까운 좀비를 쏜다. 없으면 대열을 따라간다.
class SoldierBrain
{
public:
    void update(CrowdData& crowd, const GroupData& groups, CombatScratch& scratch, CombatRandom& random,
        bool hasAmmo, float delta, CombatReport& report);

private:
    // 이동 명령이 끝났는지(도착했거나 막혔는지) 살핀다.
    void followOrder(CrowdData& crowd, const GroupData& groups, std::size_t soldier, float delta) const;
    // 사거리 안 가장 가까운 좀비. 이동 명령 중이면 앞쪽만 본다. 없으면 -1
    int nearestZombie(const CrowdData& crowd, CombatScratch& scratch, std::size_t soldier, float& distance) const;
    // 명중하면 true
    bool fire(CrowdData& crowd, const GroupData& groups, CombatRandom& random, std::size_t soldier,
        std::size_t zombie, float distance, bool hasAmmo);
    // 화면 효과용으로 사격 한 발을 남긴다.
    void recordShot(const CrowdData& crowd, CombatRandom& random, std::size_t soldier, std::size_t zombie,
        bool hit, CombatReport& report) const;
};
