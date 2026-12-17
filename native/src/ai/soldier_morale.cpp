#include "soldier_morale.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SoldierMorale::update(CrowdData& crowd, const CombatScratch& scratch, const std::vector<SquadState>& squads,
    bool hasAmmo, float delta)
{
    AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0 || agent.hp[i] <= 0.0f)
        {
            continue;
        }
        float awayX = 0.0f;
        float awayZ = 0.0f;
        const float push = pressure(crowd, scratch, hasAmmo, i, awayX, awayZ);
        if (push <= 0.0f)
        {
            agent.despair[i] -= DESPAIR_CALM_DECAY * delta;
        }
        else
        {
            const float support = DESPAIR_SUPPORT
                * static_cast<float>(std::min(SUPPORT_CAP, countSupport(crowd, scratch, i, SUPPORT_RADIUS)));
            const float rate = push * (1.5f - agent.discipline[i]) - support - DESPAIR_DECAY;
            agent.despair[i] += rate * delta;
        }
        agent.despair[i] = std::clamp(agent.despair[i], 0.0f, DESPAIR_MAX);
        decide(crowd, scratch, squads[static_cast<std::size_t>(crowd.group[i])], hasAmmo, i, awayX, awayZ);
    }
}

void SoldierMorale::witnessDeath(CrowdData& crowd, const CombatScratch& scratch, std::size_t fallen)
{
    const float radiusSq = SEEN_DEATH_RADIUS * SEEN_DEATH_RADIUS;
    scratch.soldierGrid.query(crowd.x[fallen], crowd.z[fallen], SEEN_DEATH_RADIUS, nearby);
    for (const int j : nearby)
    {
        const std::size_t mate = static_cast<std::size_t>(j);
        const float dx = crowd.x[mate] - crowd.x[fallen];
        const float dz = crowd.z[mate] - crowd.z[fallen];
        if (crowd.agent.hp[mate] > 0.0f && dx * dx + dz * dz <= radiusSq)
        {
            crowd.agent.despair[mate] = std::min(DESPAIR_MAX, crowd.agent.despair[mate] + DESPAIR_SEEN_DEATH);
        }
    }
}

void SoldierMorale::hearLoss(CrowdData& crowd, const CombatScratch& scratch, int group)
{
    for (const int j : scratch.roster[static_cast<std::size_t>(group)])
    {
        const std::size_t mate = static_cast<std::size_t>(j);
        if (crowd.agent.hp[mate] > 0.0f)
        {
            crowd.agent.despair[mate] = std::min(DESPAIR_MAX, crowd.agent.despair[mate] + DESPAIR_NEWS);
        }
    }
}

float SoldierMorale::pressure(const CrowdData& crowd, const CombatScratch& scratch, bool hasAmmo,
    std::size_t soldier, float& awayX, float& awayZ)
{
    const AgentData& agent = crowd.agent;
    const float selfX = crowd.x[soldier];
    const float selfZ = crowd.z[soldier];
    const float fearSq = FEAR_RADIUS * FEAR_RADIUS;
    const float localSq = LOCAL_ENEMY_RADIUS * LOCAL_ENEMY_RADIUS;
    const float grabSq = (BITE_RANGE + 0.3f) * (BITE_RANGE + 0.3f);

    int close = 0;
    int local = 0;
    bool grabbed = false;
    scratch.zombieGrid.query(selfX, selfZ, LOCAL_ENEMY_RADIUS, nearby);
    for (const int j : nearby)
    {
        const std::size_t zombie = static_cast<std::size_t>(j);
        if (agent.hp[zombie] <= 0.0f)
        {
            continue;
        }
        const float dx = crowd.x[zombie] - selfX;
        const float dz = crowd.z[zombie] - selfZ;
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq > localSq)
        {
            continue;
        }
        ++local;
        if (distanceSq <= fearSq)
        {
            ++close;
            // 가까운 좀비일수록 강하게 밀어낸다. 달아날 방향이다.
            const float weight = 1.0f / std::max(0.5f, distanceSq);
            awayX -= dx * weight;
            awayZ -= dz * weight;
        }
        if (distanceSq <= grabSq)
        {
            grabbed = true;
        }
    }

    float push = DESPAIR_NEAR * static_cast<float>(std::min(close, FEAR_ZOMBIE_CAP));
    if (grabbed)
    {
        push += DESPAIR_GRABBED;
    }
    if (push > 0.0f || local > 0)
    {
        push += DESPAIR_WOUND * (1.0f - std::max(0.0f, agent.hp[soldier]) / SOLDIER_HP);
    }
    if (!hasAmmo && local > 0)
    {
        push += DESPAIR_NO_AMMO;
    }
    if (agent.reload[soldier] > 0.0f && close > 0)
    {
        push += DESPAIR_RELOADING;
    }
    if (local > 0)
    {
        // 주변 동료보다 좀비가 많을수록 버거워진다. 나도 동료 수에 들어간다.
        const int friends = 1 + countSupport(crowd, scratch, soldier, LOCAL_FRIEND_RADIUS);
        const float ratio = static_cast<float>(local) / static_cast<float>(friends);
        if (ratio > 1.0f)
        {
            push += std::min(DESPAIR_RATIO_CAP, DESPAIR_RATIO * (ratio - 1.0f));
        }
    }
    return push;
}

int SoldierMorale::countSupport(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
    float radius)
{
    const AgentData& agent = crowd.agent;
    const float radiusSq = radius * radius;
    int count = 0;
    scratch.soldierGrid.query(crowd.x[soldier], crowd.z[soldier], radius, nearby);
    for (const int j : nearby)
    {
        const std::size_t mate = static_cast<std::size_t>(j);
        if (mate == soldier || agent.hp[mate] <= 0.0f || agent.broken[mate] != 0)
        {
            continue;
        }
        const float dx = crowd.x[mate] - crowd.x[soldier];
        const float dz = crowd.z[mate] - crowd.z[soldier];
        if (dx * dx + dz * dz <= radiusSq)
        {
            ++count;
        }
    }
    return count;
}

void SoldierMorale::decide(CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad, bool hasAmmo,
    std::size_t soldier, float awayX, float awayZ)
{
    AgentData& agent = crowd.agent;
    if (agent.broken[soldier] != 0)
    {
        if (agent.despair[soldier] <= DESPAIR_RALLY)
        {
            agent.broken[soldier] = 0;
        }
        return;
    }
    if (agent.despair[soldier] < DESPAIR_BREAK)
    {
        return;
    }

    // 진지를 지키라는 명령을 받았고 싸울 수 있으면 조금 더 버틴다.
    const bool holding = agent.role[soldier] == ROLE_BASE_OF_FIRE || squad.phase == PHASE_HOLD;
    const bool canFight = hasAmmo && agent.hp[soldier] > WOUNDED_HP;
    if (holding && canFight && agent.despair[soldier] < DESPAIR_BREAK * DESPAIR_HOLD_GRIT)
    {
        return;
    }
    if (canEscape(crowd, scratch, soldier, awayX, awayZ))
    {
        agent.broken[soldier] = 1;
    }
}

bool SoldierMorale::canEscape(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
    float awayX, float awayZ)
{
    const float length = std::sqrt(awayX * awayX + awayZ * awayZ);
    if (length < 0.0001f)
    {
        return true;
    }
    const float fleeX = crowd.x[soldier] + awayX / length * FLEE_DISTANCE;
    const float fleeZ = crowd.z[soldier] + awayZ / length * FLEE_DISTANCE;
    const float blockSq = ESCAPE_BLOCK_RADIUS * ESCAPE_BLOCK_RADIUS;
    scratch.zombieGrid.query(fleeX, fleeZ, ESCAPE_BLOCK_RADIUS, nearby);
    for (const int j : nearby)
    {
        const std::size_t zombie = static_cast<std::size_t>(j);
        const float dx = crowd.x[zombie] - fleeX;
        const float dz = crowd.z[zombie] - fleeZ;
        if (crowd.agent.hp[zombie] > 0.0f && dx * dx + dz * dz <= blockSq)
        {
            return false;
        }
    }
    return true;
}
