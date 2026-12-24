#pragma once

#include "combat_data.hpp"
#include "crowd_data.hpp"
#include "nav_data.hpp"

#include <vector>

// 좀비가 노릴 차량을 고른다. 보통 좀비는 사람이 안 보일 때만, 부머는 사람보다 먼저 차량을 노린다.
class VehicleSenses
{
public:
    void sense(const CrowdData& crowd, const std::vector<NavObstacle>& vehicles, CombatScratch& scratch) const;
    // 점에서 차체 상자 표면까지의 거리. 가장 가까운 표면의 점을 nearX, nearZ에 담는다.
    float distanceTo(const NavObstacle& box, float x, float z, float& nearX, float& nearZ) const;

private:
    float sightOf(const CrowdData& crowd, std::size_t zombie) const;
};
