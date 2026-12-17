#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"
#include "tactics_data.hpp"

// 병사의 사기. 가까운 좀비, 부상, 탄약, 주변 전력비가 절망을 쌓고, 곁의 동료가 덜어 준다.
// 절망이 기준을 넘으면 명령과 도주 가능 여부에 따라 버티거나 달아난다.
// 달아날 곳이 없으면 무너지지 않고 끝까지 싸운다(좀비에게는 항복이 없다).
class SoldierMorale
{
public:
    void update(CrowdData& crowd, const CombatScratch& scratch, const std::vector<SquadState>& squads,
        bool hasAmmo, float delta);
    // 눈앞에서 쓰러진 동료를 본 병사들이 흔들린다.
    void witnessDeath(CrowdData& crowd, const CombatScratch& scratch, std::size_t fallen);
    // 같은 분대원 모두가 무전으로 전사 소식을 듣는다.
    void hearLoss(CrowdData& crowd, const CombatScratch& scratch, int group);

private:
    float pressure(const CrowdData& crowd, const CombatScratch& scratch, bool hasAmmo, std::size_t soldier,
        float& awayX, float& awayZ);
    int countSupport(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float radius);
    void decide(CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad, bool hasAmmo,
        std::size_t soldier, float awayX, float awayZ);
    bool canEscape(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float awayX,
        float awayZ);

    std::vector<int> nearby;
};
