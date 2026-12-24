#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"

// 좀비 한 마리의 판단은 단순하다. 보이는 병사는 쫓아가서 물고, 안 보이면
// 군집 신호(HordeSignals)로 받은 위치를 여러 방향에서 둘러싸듯 몰려간다. 총에 맞으면 잠깐 느려진다.
class ZombieBrain
{
public:
    void update(CrowdData& crowd, const CombatScratch& scratch, float delta, CombatReport& report);

private:
    void chase(CrowdData& crowd, std::size_t zombie, int target, float speed);
    void surround(CrowdData& crowd, std::size_t zombie, float speed);
    void bite(CrowdData& crowd, std::size_t zombie, int target);
    // 차체에 붙어 두드린다.
    void attackVehicle(CrowdData& crowd, const CombatScratch& scratch, std::size_t zombie, float speed,
        CombatReport& report);
    // 물 수 있으면 다음 공격까지의 시간을 새로 잰다.
    bool strikes(CrowdData& crowd, std::size_t zombie, float x, float z);
};
