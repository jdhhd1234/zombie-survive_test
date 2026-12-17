#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"

// 전투 단계를 시작할 때 살아 있는 유닛을 격자에 담고, 어떤 좀비가 누구를 노리는지 정한다.
class CombatSenses
{
public:
    void sense(const CrowdData& crowd, CombatScratch& scratch);

private:
    void markUnits(const CrowdData& crowd, CombatScratch& scratch);
    void findThreats(const CrowdData& crowd, CombatScratch& scratch);
};
