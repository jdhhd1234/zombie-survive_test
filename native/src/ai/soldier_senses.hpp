#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"
#include "squad_radio.hpp"
#include "tactics_data.hpp"

// 병사 한 명의 감지와 기억.
// 시야 안의 좀비는 직접 보고, 분대 보고로 위치를 아는 좀비는 사거리까지 찾아본다.
// 본 좀비는 기억에 남고, 가려지면 신뢰도가 MEMORY_FADE초에 걸쳐 0으로 줄어든다.
// 본 것은 분대에 보고한다.
class SoldierSenses
{
public:
    void perceive(CrowdData& crowd, const CombatScratch& scratch, std::vector<SquadState>& squads,
        SquadRadio& radio, float delta);

private:
    void fade(AgentData& agent, const CombatScratch& scratch, std::size_t soldier, float delta);
    void look(CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad, bool cued,
        std::size_t soldier);
    void remember(CrowdData& crowd, std::size_t soldier, std::size_t zombie);
    void reportSeen(CrowdData& crowd, SquadState& squad, SquadRadio& radio, std::size_t soldier);
    bool isReported(const SquadState& squad, std::uint32_t uid) const;
    // 기억을 고를 때 쓰는 값. 클수록 남길 가치가 있다.
    float keepScore(const CrowdData& crowd, std::size_t soldier, std::size_t slot) const;

    std::vector<int> nearby;
};
