#include "soldier_brain.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SoldierBrain::update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    const std::vector<SquadState>& squads, const SquadTactics& tactics, CombatRandom& random, bool hasAmmo,
    float delta, CombatReport& report)
{
    AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 이번 단계에 좀비에게 쓰러진 병사는 움직이지도 쏘지도 못한다.
        if (scratch.isSoldier[i] == 0 || agent.hp[i] <= 0.0f)
        {
            continue;
        }
        const SquadState& squad = squads[static_cast<std::size_t>(crowd.group[i])];
        agent.cooldown[i] = std::max(0.0f, agent.cooldown[i] - delta);
        if (agent.reload[i] > 0.0f)
        {
            agent.reload[i] -= delta;
            if (agent.reload[i] <= 0.0f)
            {
                agent.reload[i] = 0.0f;
                agent.rounds[i] = MAGAZINE_SIZE;
            }
        }

        // 무너진 병사는 쏘지 않고 달아나기만 한다.
        if (agent.broken[i] != 0)
        {
            agent.state[i] = SOLDIER_BROKEN;
            flee(crowd, scratch, squad, i);
            continue;
        }

        bool moving = false;
        move(crowd, groups, scratch, squad, tactics, i, moving);
        if (agent.reload[i] > 0.0f)
        {
            agent.state[i] = SOLDIER_RELOAD;
            continue;
        }
        if (agent.cooldown[i] > 0.0f)
        {
            continue;
        }

        float range = MELEE_RANGE;
        if (hasAmmo)
        {
            range = FIRE_RANGE;
        }
        const int slot = pickTarget(crowd, scratch, squad, i, range);
        if (slot < 0)
        {
            // 쏠 것이 없을 때 반쯤 빈 탄창은 갈아 둔다.
            if (hasAmmo && agent.rounds[i] < MAGAZINE_SIZE / 2)
            {
                agent.reload[i] = RELOAD_TIME;
            }
            continue;
        }
        fire(crowd, groups, scratch, random, i, static_cast<std::size_t>(slot), range, hasAmmo, moving);
        if (hasAmmo)
        {
            ++report.shots[crowd.group[i]];
        }
    }
}

int SoldierBrain::nearestVisible(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
    float& distance) const
{
    const AgentData& agent = crowd.agent;
    int nearest = -1;
    float bestSq = 0.0f;
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        if (agent.memVisible[slot] == 0)
        {
            continue;
        }
        const int j = indexOf(scratch, agent.memUid[slot]);
        if (j < 0)
        {
            continue;
        }
        const float dx = crowd.x[static_cast<std::size_t>(j)] - crowd.x[soldier];
        const float dz = crowd.z[static_cast<std::size_t>(j)] - crowd.z[soldier];
        if (nearest < 0 || dx * dx + dz * dz < bestSq)
        {
            bestSq = dx * dx + dz * dz;
            nearest = j;
        }
    }
    distance = std::sqrt(bestSq);
    return nearest;
}

void SoldierBrain::move(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    const SquadState& squad, const SquadTactics& tactics, std::size_t soldier, bool& moving)
{
    AgentData& agent = crowd.agent;
    const bool wounded = agent.hp[soldier] <= WOUNDED_HP;
    float slotX = 0.0f;
    float slotZ = 0.0f;
    tactics.slotOf(crowd, squad, soldier, slotX, slotZ);
    if (wounded && squad.op != SQUAD_ADVANCE)
    {
        // 크게 다친 병사는 교전 중에 분대 중심 뒤쪽으로 물러난다.
        slotX = squad.centerX - std::sin(squad.bearing) * WOUNDED_PULLBACK;
        slotZ = squad.centerZ - std::cos(squad.bearing) * WOUNDED_PULLBACK;
    }
    float speed = groups.speed[static_cast<std::size_t>(crowd.group[soldier])];
    if (wounded)
    {
        speed *= WOUNDED_SPEED;
    }

    float near = 0.0f;
    const int zombie = nearestVisible(crowd, scratch, soldier, near);
    if (zombie >= 0 && near <= REPOSITION_RANGE && near > BITE_RANGE)
    {
        // 너무 가까이 온 좀비에게서 한 걸음 물러나며 쏜다. 이미 붙잡혔으면 그 자리에서 싸운다.
        const std::size_t z = static_cast<std::size_t>(zombie);
        const float awayX = (crowd.x[soldier] - crowd.x[z]) / std::max(0.01f, near);
        const float awayZ = (crowd.z[soldier] - crowd.z[z]) / std::max(0.01f, near);
        moveTo(crowd, soldier, crowd.x[soldier] + awayX * REPOSITION_STEP,
            crowd.z[soldier] + awayZ * REPOSITION_STEP, REPOSITION_SPEED);
        agent.state[soldier] = SOLDIER_REPOSITION;
        moving = true;
        return;
    }

    const float dx = slotX - crowd.x[soldier];
    const float dz = slotZ - crowd.z[soldier];
    moving = dx * dx + dz * dz > SLOT_REACHED * SLOT_REACHED;
    if (moving && zombie >= 0 && near <= HALT_RANGE && squad.op != SQUAD_RECOVER && !wounded)
    {
        // 가는 길이 보이는 좀비 쪽이면 분대 판단을 기다리지 않고 멈춰서 쏜다.
        const std::size_t z = static_cast<std::size_t>(zombie);
        const float towardX = crowd.x[z] - crowd.x[soldier];
        const float towardZ = crowd.z[z] - crowd.z[soldier];
        if (dx * towardX + dz * towardZ > 0.0f)
        {
            slotX = crowd.x[soldier];
            slotZ = crowd.z[soldier];
            moving = false;
        }
    }
    moveTo(crowd, soldier, slotX, slotZ, speed);
    if (wounded)
    {
        agent.state[soldier] = SOLDIER_WOUNDED;
    }
    else if (moving && squad.op == SQUAD_RECOVER)
    {
        agent.state[soldier] = SOLDIER_RETREAT;
    }
    else if (moving)
    {
        agent.state[soldier] = SOLDIER_ADVANCE;
    }
    else
    {
        agent.state[soldier] = SOLDIER_IN_POSITION;
    }
}

void SoldierBrain::flee(CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad,
    std::size_t soldier)
{
    const AgentData& agent = crowd.agent;
    // 보이는 좀비에게서 멀어진다. 가까운 좀비일수록 강하게 밀어낸다.
    float dirX = 0.0f;
    float dirZ = 0.0f;
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        if (agent.memVisible[slot] == 0 || indexOf(scratch, agent.memUid[slot]) < 0)
        {
            continue;
        }
        const float dx = crowd.x[soldier] - agent.memX[slot];
        const float dz = crowd.z[soldier] - agent.memZ[slot];
        const float weight = 1.0f / std::max(0.5f, dx * dx + dz * dz);
        dirX += dx * weight;
        dirZ += dz * weight;
    }
    if (dirX * dirX + dirZ * dirZ < 0.000001f)
    {
        // 보이는 좀비가 없으면 분대 쪽으로 간다.
        dirX = squad.centerX - crowd.x[soldier];
        dirZ = squad.centerZ - crowd.z[soldier];
    }
    const float length = std::sqrt(dirX * dirX + dirZ * dirZ);
    if (length < 0.001f)
    {
        moveTo(crowd, soldier, crowd.x[soldier], crowd.z[soldier], FLEE_SPEED);
        return;
    }
    moveTo(crowd, soldier, crowd.x[soldier] + dirX / length * FLEE_DISTANCE,
        crowd.z[soldier] + dirZ / length * FLEE_DISTANCE, FLEE_SPEED);
}

int SoldierBrain::pickTarget(const CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad,
    std::size_t soldier, float range) const
{
    const AgentData& agent = crowd.agent;
    int best = -1;
    float bestScore = 0.0f;
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        const std::uint32_t uid = agent.memUid[slot];
        const int j = indexOf(scratch, uid);
        // 처음 본 좀비는 반응시간이 지나야 쏠 수 있다.
        if (j < 0 || scratch.isZombie[static_cast<std::size_t>(j)] == 0 || agent.hp[static_cast<std::size_t>(j)] <= 0.0f
            || agent.memKnown[slot] < agent.reaction[soldier])
        {
            continue;
        }
        const float trust = confidence(agent, slot);
        if (trust < MEMORY_MIN_CONFIDENCE)
        {
            continue;
        }
        const float dx = agent.memX[slot] - crowd.x[soldier];
        const float dz = agent.memZ[slot] - crowd.z[soldier];
        const float distance = std::sqrt(dx * dx + dz * dz);
        if (distance > range)
        {
            continue;
        }
        float score = SCORE_CONFIDENCE * trust - SCORE_DISTANCE * distance;
        if (scratch.threatTarget[static_cast<std::size_t>(j)] == static_cast<int>(soldier))
        {
            score += SCORE_TARGETS_ME;
        }
        if (uid == squad.focusUid)
        {
            score += SCORE_FOCUS;
        }
        if (agent.memVisible[slot] != 0)
        {
            score += SCORE_VISIBLE;
        }
        if (best < 0 || score > bestScore)
        {
            bestScore = score;
            best = static_cast<int>(slot);
        }
    }
    return best;
}

void SoldierBrain::fire(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    CombatRandom& random, std::size_t soldier, std::size_t slot, float range, bool hasAmmo, bool moving)
{
    AgentData& agent = crowd.agent;
    const std::size_t zombie = static_cast<std::size_t>(indexOf(scratch, agent.memUid[slot]));
    const float aimX = agent.memX[slot] - crowd.x[soldier];
    const float aimZ = agent.memZ[slot] - crowd.z[soldier];
    const float distance = std::sqrt(aimX * aimX + aimZ * aimZ);

    float chance = BASE_HIT * (1.0f - RANGE_FALLOFF * distance / range)
        * groups.skill[static_cast<std::size_t>(crowd.group[soldier])];
    chance *= 1.0f - DESPAIR_AIM_LOSS * std::min(1.0f, agent.despair[soldier] / DESPAIR_BREAK);
    if (moving)
    {
        chance *= MOVING_AIM;
    }
    if (agent.hp[soldier] <= WOUNDED_HP)
    {
        chance *= WOUNDED_AIM;
    }
    if (!hasAmmo)
    {
        chance *= NO_AMMO_AIM;
    }
    if (agent.memVisible[slot] == 0)
    {
        // 안 보이는 좀비는 기억한 자리로 쏜다. 좀비가 그 자리를 떠났으면 빗나간다.
        chance *= confidence(agent, slot);
        const float offX = crowd.x[zombie] - agent.memX[slot];
        const float offZ = crowd.z[zombie] - agent.memZ[slot];
        if (offX * offX + offZ * offZ > BLIND_TOLERANCE * BLIND_TOLERANCE)
        {
            chance = 0.0f;
        }
    }

    crowd.heading[soldier] = std::atan2(aimX, aimZ);
    agent.cooldown[soldier] = FIRE_INTERVAL * (0.85f + 0.3f * random.next());
    if (random.next() < chance)
    {
        agent.hp[zombie] -= HIT_DAMAGE;
        agent.stagger[zombie] = STAGGER_TIME;
        agent.aggro[zombie] = 1;
    }

    if (!hasAmmo)
    {
        return;
    }
    --agent.rounds[soldier];
    if (agent.rounds[soldier] <= 0)
    {
        agent.reload[soldier] = RELOAD_TIME;
    }
}

float SoldierBrain::confidence(const AgentData& agent, std::size_t slot) const
{
    if (agent.memVisible[slot] != 0)
    {
        return 1.0f;
    }
    return std::max(0.0f, 1.0f - agent.memSince[slot] / MEMORY_FADE);
}

int SoldierBrain::indexOf(const CombatScratch& scratch, std::uint32_t uid) const
{
    if (uid == NO_UID || uid >= scratch.uidIndex.size())
    {
        return -1;
    }
    return scratch.uidIndex[uid];
}

void SoldierBrain::moveTo(CrowdData& crowd, std::size_t soldier, float x, float z, float speed)
{
    crowd.moveX[soldier] = x;
    crowd.moveZ[soldier] = z;
    crowd.moveSpeed[soldier] = speed;
}
