#pragma once

#include "cohesion_data.hpp"
#include "crowd_data.hpp"
#include "nav_world.hpp"

#include <cstddef>
#include <vector>

// 가까운 곳으로 함께 가는 병사를 한 팀으로 보고, 대형을 지키며 이동하도록 판단한다.
class SquadCohesion
{
public:
    void update(const CrowdData& crowd, const GroupData& groups, const NavWorld& nav, CohesionData& data);

private:
    void judgeTeam(const CrowdData& crowd, std::size_t a, CohesionData& data) const;
    void judgeSpacing(const CrowdData& crowd, std::size_t a, CohesionData& data) const;

    std::vector<int> soldiers;
    std::vector<float> goalX; // soldiers와 같은 순서
    std::vector<float> goalZ;
};
