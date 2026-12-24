#include "soldier_brain.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SoldierBrain::update(CrowdData& crowd, const GroupData& groups, CombatScratch& scratch, CombatRandom& random,
    bool hasAmmo, float delta, CombatReport& report)
{
    AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0)
        {
            continue;
        }
        agent.cooldown[i] = std::max(0.0f, agent.cooldown[i] - delta);
        if (agent.reload[i] > 0.0f)
        {
            agent.reload[i] = std::max(0.0f, agent.reload[i] - delta);
            if (agent.reload[i] <= 0.0f)
            {
                agent.rounds[i] = MAGAZINE_SIZE;
            }
        }

        followOrder(crowd, groups, i, delta);
        const bool ordered = agent.order[i] > 0.0f;
        float distance = 0.0f;
        const int target = nearestZombie(crowd, scratch, i, distance);
        if (target < 0)
        {
            agent.state[i] = SOLDIER_ADVANCE;
            crowd.moveSpeed[i] = 0.0f; // 대열 자리로 돌아간다
            continue;
        }

        if (ordered)
        {
            crowd.moveSpeed[i] = 0.0f; // 쏘더라도 멈추지 않는다
        }
        else
        {
            // 제자리에 서서 좀비를 본다.
            crowd.moveX[i] = crowd.x[i];
            crowd.moveZ[i] = crowd.z[i];
            crowd.moveSpeed[i] = groups.speed[static_cast<std::size_t>(crowd.group[i])];
            crowd.heading[i] = std::atan2(crowd.x[target] - crowd.x[i], crowd.z[target] - crowd.z[i]);
        }

        if (agent.reload[i] > 0.0f)
        {
            agent.state[i] = SOLDIER_RELOAD;
            continue;
        }
        agent.state[i] = SOLDIER_FIRE;
        // 탄약이 없으면 붙은 좀비만 개머리판으로 친다.
        if (agent.cooldown[i] > 0.0f || (!hasAmmo && distance > MELEE_RANGE))
        {
            continue;
        }
        const std::size_t zombie = static_cast<std::size_t>(target);
        const bool hit = fire(crowd, groups, random, i, zombie, distance, hasAmmo);
        ++report.shots[static_cast<std::size_t>(crowd.group[i])];
        if (hit && agent.hp[zombie] <= 0.0f)
        {
            ++report.kills[static_cast<std::size_t>(crowd.group[i])];
        }
        recordShot(crowd, random, i, zombie, hit, report);
    }
}

void SoldierBrain::followOrder(CrowdData& crowd, const GroupData& groups, std::size_t soldier, float delta) const
{
    float& order = crowd.agent.order[soldier];
    if (order <= 0.0f)
    {
        return;
    }
    const std::size_t group = static_cast<std::size_t>(crowd.group[soldier]);
    const float left = std::hypot(groups.targetX[group] + crowd.offsetX[soldier] - crowd.x[soldier],
        groups.targetZ[group] + crowd.offsetZ[soldier] - crowd.z[soldier]);
    if (left < ORDER_ARRIVED)
    {
        order = 0.0f;
        return;
    }
    if (crowd.pace[soldier] > ORDER_MIN_PACE)
    {
        order = ORDER_PATIENCE;
        return;
    }
    order -= delta;
}

int SoldierBrain::nearestZombie(const CrowdData& crowd, CombatScratch& scratch, std::size_t soldier,
    float& distance) const
{
    float bestSq = FIRE_RANGE * FIRE_RANGE;
    int best = -1;
    const bool ordered = crowd.agent.order[soldier] > 0.0f;
    const float aheadX = std::sin(crowd.heading[soldier]);
    const float aheadZ = std::cos(crowd.heading[soldier]);
    scratch.zombieGrid.query(crowd.x[soldier], crowd.z[soldier], FIRE_RANGE, scratch.nearby);
    for (const int j : scratch.nearby)
    {
        const float dx = crowd.x[j] - crowd.x[soldier];
        const float dz = crowd.z[j] - crowd.z[soldier];
        if (ordered && dx * aheadX + dz * aheadZ < 0.0f)
        {
            continue;
        }
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq < bestSq && crowd.agent.hp[j] > 0.0f)
        {
            bestSq = distanceSq;
            best = j;
        }
    }
    distance = std::sqrt(bestSq);
    return best;
}

bool SoldierBrain::fire(CrowdData& crowd, const GroupData& groups, CombatRandom& random, std::size_t soldier,
    std::size_t zombie, float distance, bool hasAmmo)
{
    AgentData& agent = crowd.agent;
    float chance = BASE_HIT * (1.0f - RANGE_FALLOFF * distance / FIRE_RANGE)
        * groups.skill[static_cast<std::size_t>(crowd.group[soldier])];
    if (!hasAmmo)
    {
        chance *= NO_AMMO_AIM;
    }
    if (agent.order[soldier] > 0.0f)
    {
        chance *= MOVING_AIM;
    }
    if (crowd.altitude[zombie] > FLY_BITE_HEIGHT)
    {
        chance *= FLYING_AIM;
    }

    agent.cooldown[soldier] = FIRE_INTERVAL * (0.85f + 0.3f * random.next());
    const bool hit = random.next() < chance;
    if (hit)
    {
        agent.hp[zombie] -= HIT_DAMAGE;
        agent.stagger[zombie] = STAGGER_TIME;
        agent.aggro[zombie] = 1;
    }

    if (!hasAmmo)
    {
        return hit;
    }
    --agent.rounds[soldier];
    if (agent.rounds[soldier] <= 0)
    {
        agent.reload[soldier] = RELOAD_TIME;
    }
    return hit;
}

void SoldierBrain::recordShot(const CrowdData& crowd, CombatRandom& random, std::size_t soldier,
    std::size_t zombie, bool hit, CombatReport& report) const
{
    float endX = crowd.x[zombie];
    float endZ = crowd.z[zombie];
    if (!hit)
    {
        // 빗나간 탄은 표적 옆 땅에 떨어진다.
        endX += (random.next() - 0.5f) * 2.0f * MISS_SPREAD;
        endZ += (random.next() - 0.5f) * 2.0f * MISS_SPREAD;
    }
    float hitFlag = 0.0f;
    if (hit)
    {
        hitFlag = 1.0f;
    }
    report.shotEvents.insert(report.shotEvents.end(),
        { crowd.x[soldier], crowd.z[soldier], endX, endZ, hitFlag, crowd.altitude[zombie] });
}
