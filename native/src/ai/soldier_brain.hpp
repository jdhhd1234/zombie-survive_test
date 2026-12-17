#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"

// 병사 한 명의 판단: 공포, 정지 또는 도주, 표적 선택, 사격, 재장전.
// 혼자일 때는 단순하게 움직이고, 동료가 곁에 있을수록 판단이 좋아진다.
class SoldierBrain
{
public:
    void update(CrowdData& crowd, const GroupData& groups, CombatScratch& scratch, CombatRandom& random,
        bool hasAmmo, float delta, CombatReport& report);

private:
    void feelFear(CrowdData& crowd, CombatScratch& scratch, std::size_t soldier, float delta);
    int pickTarget(const CrowdData& crowd, CombatScratch& scratch, std::size_t soldier, float range, bool informed,
        float& distance);
    void fire(CrowdData& crowd, const GroupData& groups, CombatScratch& scratch, CombatRandom& random,
        std::size_t soldier, int target, float distance, float range, bool hasAmmo);
    bool isMoving(const CrowdData& crowd, const GroupData& groups, std::size_t soldier) const;
};
