#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"
#include "tactics_data.hpp"

#include <vector>

// 소대(무리)를 8명 조로 나누고, 조장과 조원이 설 자리를 정한다.
// 소대장(SquadTactics)이 정한 지점을 조마다 옆으로 나눠 맡고, 조장은 그 지점으로,
// 조원은 조장 뒤 쐐기 대형으로 따라간다. 조장이 멈추면 조원은 조의 지점 주변에 흩어져 선다.
class FireTeams
{
public:
    void organize(CrowdData& crowd, CombatScratch& scratch, const std::vector<SquadState>& squads);
    // 대열을 따라가는 병사의 자리와 걸음 배율
    void slotOf(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float& x, float& z,
        float& pace) const;
    bool isLeader(const CombatScratch& scratch, std::size_t soldier) const;

private:
    void assignTeams(CrowdData& crowd, const std::vector<int>& roster);
    void planGroup(const CrowdData& crowd, CombatScratch& scratch, const SquadState& squad, int group);
    float hashUid(std::uint32_t uid, std::uint32_t salt) const;

    std::vector<std::vector<int>> members;
    std::vector<int> counts;
};
