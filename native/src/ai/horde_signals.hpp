#pragma once

#include "combat_data.hpp"
#include "combat_random.hpp"
#include "crowd_data.hpp"

#include <cstdint>
#include <vector>

// 좀비 군집 신호. 개별 좀비는 단순하게 두고, 병사 위치 정보가 무리 전체로 퍼지게 한다.
// 1) 병사를 본 좀비는 위치를 정확히 안다.
// 2) 총소리를 들은 좀비는 쏜 곳을 거리에 비례한 오차로 짐작한다.
// 3) 위치를 아는 좀비는 울부짖어 주변 좀비에게 전하고, 전해 들은 좀비가 다시 전한다.
// 따라가는 일(포위 이동)은 ZombieBrain이 leadX, leadZ를 보고 한다.
class HordeSignals
{
public:
    // 정보가 낡아 가는 시간을 진행한다. 전투 단계 처음에 부른다.
    void age(CrowdData& crowd, const CombatScratch& scratch, float delta);
    void spot(CrowdData& crowd, const CombatScratch& scratch);
    // shotEvents: SHOT_EVENT_FIELDS개씩 (쏜 x, z, 맞은 곳 x, z, 명중 여부)
    void hearShots(CrowdData& crowd, CombatScratch& scratch, CombatRandom& random,
        const std::vector<float>& shotEvents);
    // 울부짖은 좀비의 위치를 report.shoutEvents에 x, z로 남긴다.
    void relay(CrowdData& crowd, CombatScratch& scratch, CombatRandom& random, CombatReport& report);

private:
    void learn(AgentData& agent, std::size_t zombie, float x, float z, float time, std::uint8_t hops);
    bool knowsBetter(const AgentData& agent, std::size_t zombie, float time) const;

    std::vector<int> shouters;
};
