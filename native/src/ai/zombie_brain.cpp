#include "zombie_brain.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void ZombieBrain::update(CrowdData& crowd, const CombatScratch& scratch, float delta)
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
        if (target >= 0)
        {
            crowd.agent.aggro[i] = 1;
        }
        if (crowd.agent.aggro[i] == 0)
        {
            continue;
        }

        float speed = CHASE_SPEED;
        if (crowd.agent.stagger[i] > 0.0f)
        {
            speed *= STAGGER_SLOW;
        }
        if (target < 0)
        {
            // 놓친 병사를 찾아 헤매지 않고 그 자리에 선다.
            crowd.moveX[i] = crowd.x[i];
            crowd.moveZ[i] = crowd.z[i];
            crowd.moveSpeed[i] = speed;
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

void ZombieBrain::bite(CrowdData& crowd, std::size_t zombie, int target)
{
    crowd.moveX[zombie] = crowd.x[zombie];
    crowd.moveZ[zombie] = crowd.z[zombie];
    crowd.heading[zombie] = std::atan2(crowd.x[target] - crowd.x[zombie], crowd.z[target] - crowd.z[zombie]);
    if (crowd.agent.cooldown[zombie] > 0.0f)
    {
        return;
    }
    crowd.agent.cooldown[zombie] = BITE_INTERVAL;
    crowd.agent.hp[target] -= BITE_DAMAGE;
    crowd.agent.despair[target] = std::min(DESPAIR_MAX, crowd.agent.despair[target] + DESPAIR_PER_BITE);
}
