#include "vehicle_senses.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void VehicleSenses::sense(const CrowdData& crowd, const std::vector<NavObstacle>& vehicles,
    CombatScratch& scratch) const
{
    const std::size_t count = crowd.x.size();
    scratch.vehicleTarget.assign(count, -1);
    scratch.vehicleX.assign(count, 0.0f);
    scratch.vehicleZ.assign(count, 0.0f);
    if (vehicles.empty())
    {
        return;
    }
    for (std::size_t i = 0; i < count; ++i)
    {
        const bool hunter = crowd.kind[i] == UNIT_KIND_BOOMER;
        if (scratch.isZombie[i] == 0 || (scratch.threatTarget[i] >= 0 && !hunter))
        {
            continue;
        }
        float best = sightOf(crowd, i);
        for (std::size_t v = 0; v < vehicles.size(); ++v)
        {
            float nearX = 0.0f;
            float nearZ = 0.0f;
            const float distance = distanceTo(vehicles[v], crowd.x[i], crowd.z[i], nearX, nearZ);
            if (distance < best)
            {
                best = distance;
                scratch.vehicleTarget[i] = static_cast<int>(v);
                scratch.vehicleX[i] = nearX;
                scratch.vehicleZ[i] = nearZ;
            }
        }
        if (scratch.vehicleTarget[i] >= 0)
        {
            scratch.threatTarget[i] = -1;
            scratch.threatDist[i] = best;
        }
    }
}

float VehicleSenses::distanceTo(const NavObstacle& box, float x, float z, float& nearX, float& nearZ) const
{
    const float dx = x - box.x;
    const float dz = z - box.z;
    const float localX = std::clamp(dx * box.cosA - dz * box.sinA, -box.halfX, box.halfX);
    const float localZ = std::clamp(dx * box.sinA + dz * box.cosA, -box.halfZ, box.halfZ);
    nearX = box.x + localX * box.cosA + localZ * box.sinA;
    nearZ = box.z - localX * box.sinA + localZ * box.cosA;
    return std::hypot(x - nearX, z - nearZ);
}

float VehicleSenses::sightOf(const CrowdData& crowd, std::size_t zombie) const
{
    if (crowd.kind[zombie] == UNIT_KIND_BOOMER)
    {
        return BOOMER_SIGHT;
    }
    if (crowd.agent.aggro[zombie] != 0)
    {
        return CHASE_RADIUS;
    }
    return AGGRO_RADIUS;
}
