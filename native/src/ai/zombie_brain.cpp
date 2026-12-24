#include "zombie_brain.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void ZombieBrain::update(CrowdData& crowd, const CombatScratch& scratch, float delta, CombatReport& report)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isZombie[i] == 0)
        {
            continue;
        }
        crowd.agent.stagger[i] = std::max(0.0f, crowd.agent.stagger[i] - delta);
        crowd.agent.cooldown[i] = std::max(0.0f, crowd.agent.cooldown[i] - delta);

        const int target = scratch.threatTarget[i];
        const bool onVehicle = scratch.vehicleTarget[i] >= 0;
        if (target >= 0 || onVehicle)
        {
            crowd.agent.aggro[i] = 1;
        }
        if (crowd.kind[i] == UNIT_KIND_BOOMER && (target >= 0 || onVehicle)
            && scratch.threatDist[i] < BOOMER_TRIGGER)
        {
            crowd.agent.hp[i] = 0.0f; // SquadCombat이 죽은 부머를 터뜨린다
            continue;
        }
        if (crowd.agent.aggro[i] == 0 || (target < 0 && !onVehicle && crowd.agent.leadTime[i] <= 0.0f))
        {
            // 쫓을 것이 없으면 무리의 목표로 돌아간다. 구역 좀비는 무리 속도가 0이라 그 자리에 선다.
            crowd.moveSpeed[i] = 0.0f;
            continue;
        }

        float speed = KIND_TRAITS[crowd.kind[i]].speed;
        if (crowd.agent.stagger[i] > 0.0f)
        {
            speed *= STAGGER_SLOW;
        }
        if (onVehicle)
        {
            attackVehicle(crowd, scratch, i, speed, report);
        }
        else if (target < 0)
        {
            surround(crowd, i, speed * HORDE_PACE);
        }
        else if (scratch.threatDist[i] > BITE_RANGE)
        {
            chase(crowd, i, target, speed);
        }
        else
        {
            bite(crowd, i, target);
        }
    }
}

void ZombieBrain::chase(CrowdData& crowd, std::size_t zombie, int target, float speed)
{
    // 같은 병사를 쫓는 좀비들이 한 점에 겹치지 않도록 둘레에 나눠 선다.
    const float angle = static_cast<float>(crowd.agent.uid[zombie] % 1024u) * 2.3999632f;
    crowd.moveX[zombie] = crowd.x[target] + std::cos(angle) * CROWD_RING;
    crowd.moveZ[zombie] = crowd.z[target] + std::sin(angle) * CROWD_RING;
    crowd.moveSpeed[zombie] = speed;
}

void ZombieBrain::surround(CrowdData& crowd, std::size_t zombie, float speed)
{
    AgentData& agent = crowd.agent;
    const float leadX = agent.leadX[zombie];
    const float leadZ = agent.leadZ[zombie];
    const float dx = crowd.x[zombie] - leadX;
    const float dz = crowd.z[zombie] - leadZ;
    const float distance = std::sqrt(dx * dx + dz * dz);
    crowd.moveSpeed[zombie] = speed;

    if (distance > FLANK_RADIUS * 1.5f)
    {
        // 자기가 온 쪽에서 옆으로 조금씩 비켜 선 자리로 간다. 여러 방향에서 와서 둘러싼다.
        const float spread = (static_cast<float>((agent.uid[zombie] * 2654435761u) >> 22) / 1023.0f - 0.5f)
            * FLANK_SPREAD;
        const float angle = std::atan2(dz, dx) + spread;
        crowd.moveX[zombie] = leadX + std::cos(angle) * FLANK_RADIUS;
        crowd.moveZ[zombie] = leadZ + std::sin(angle) * FLANK_RADIUS;
        return;
    }

    // 다 둘러쌌으면 안쪽으로 조여 들어간다. 그래도 아무도 없으면 곧 잊는다.
    crowd.moveX[zombie] = leadX;
    crowd.moveZ[zombie] = leadZ;
    if (distance < SEARCH_RADIUS)
    {
        agent.leadTime[zombie] = std::min(agent.leadTime[zombie], SEARCH_MEMORY);
    }
}

void ZombieBrain::bite(CrowdData& crowd, std::size_t zombie, int target)
{
    if (strikes(crowd, zombie, crowd.x[target], crowd.z[target]))
    {
        crowd.agent.hp[target] -= KIND_TRAITS[crowd.kind[zombie]].biteDamage;
    }
}

void ZombieBrain::attackVehicle(CrowdData& crowd, const CombatScratch& scratch, std::size_t zombie, float speed,
    CombatReport& report)
{
    if (scratch.threatDist[zombie] > BITE_RANGE)
    {
        crowd.moveX[zombie] = scratch.vehicleX[zombie];
        crowd.moveZ[zombie] = scratch.vehicleZ[zombie];
        crowd.moveSpeed[zombie] = speed;
        return;
    }
    if (strikes(crowd, zombie, scratch.vehicleX[zombie], scratch.vehicleZ[zombie]))
    {
        report.vehicleDamage[static_cast<std::size_t>(scratch.vehicleTarget[zombie])]
            += KIND_TRAITS[crowd.kind[zombie]].biteDamage;
    }
}

bool ZombieBrain::strikes(CrowdData& crowd, std::size_t zombie, float x, float z)
{
    crowd.moveX[zombie] = crowd.x[zombie];
    crowd.moveZ[zombie] = crowd.z[zombie];
    crowd.heading[zombie] = std::atan2(x - crowd.x[zombie], z - crowd.z[zombie]);
    if (crowd.agent.cooldown[zombie] > 0.0f || crowd.altitude[zombie] > FLY_BITE_HEIGHT)
    {
        return false;
    }
    crowd.agent.cooldown[zombie] = KIND_TRAITS[crowd.kind[zombie]].biteInterval;
    return true;
}
