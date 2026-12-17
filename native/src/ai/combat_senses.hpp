#pragma once

#include "combat_data.hpp"

// 전투 단계를 시작할 때 누가 누구 곁에 있고, 어떤 좀비가 누구를 노리는지 파악한다.
class CombatSenses
{
public:
    void sense(const CrowdData& crowd, CombatScratch& scratch);

private:
    void markUnits(const CrowdData& crowd, CombatScratch& scratch);
    void countAllies(const CrowdData& crowd, CombatScratch& scratch);
    void findThreats(const CrowdData& crowd, CombatScratch& scratch);
};
