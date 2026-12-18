#include "soldier_brain.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SoldierBrain::update(CrowdData& crowd, const GroupData& groups, const NavWorld& nav,
    const CombatScratch& scratch, const std::vector<SquadState>& squads, const SquadTactics& tactics,
    const FireTeams& teams, CombatRandom& random, bool hasAmmo, float delta, CombatReport& report)
{
    AgentData& agent = crowd.agent;
    cover.begin(crowd, nav);
    medic.update(crowd, scratch);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 이번 단계에 좀비에게 쓰러진 병사는 움직이지도 쏘지도 못한다.
        if (scratch.isSoldier[i] == 0 || agent.hp[i] <= 0.0f)
        {
            continue;
        }
        const std::uint8_t before = agent.state[i];
        const SquadState& squad = squads[static_cast<std::size_t>(crowd.group[i])];
        agent.cooldown[i] = std::max(0.0f, agent.cooldown[i] - delta);
        agent.alertTime[i] = std::max(0.0f, agent.alertTime[i] - delta);
        agent.radioTime[i] = std::max(0.0f, agent.radioTime[i] - delta);
        if (agent.reload[i] > 0.0f)
        {
            agent.reload[i] -= delta;
            if (agent.reload[i] <= 0.0f)
            {
                agent.reload[i] = 0.0f;
                agent.rounds[i] = MAGAZINE_SIZE;
            }
        }

        if (agent.broken[i] != 0)
        {
            // 무너진 병사는 쏘지 않고 달아나기만 한다.
            agent.state[i] = SOLDIER_BROKEN;
            cover.release(crowd, i);
            flee(crowd, scratch, squad, i);
        }
        else if (!duty(crowd, scratch, squad, i, groups.speed[static_cast<std::size_t>(crowd.group[i])], delta))
        {
            bool moving = false;
            move(crowd, groups, nav, scratch, squad, tactics, teams, i, delta, moving);
            notice(crowd, squad, i, moving);
            if (agent.reload[i] > 0.0f)
            {
                if (agent.state[i] != SOLDIER_IN_COVER && agent.state[i] != SOLDIER_TAKE_COVER)
                {
                    agent.state[i] = SOLDIER_RELOAD;
                }
            }
            else if (agent.cooldown[i] <= 0.0f)
            {
                float range = MELEE_RANGE;
                if (hasAmmo)
                {
                    range = FIRE_RANGE;
                }
                const int slot = pickTarget(crowd, scratch, squad, i, range);
                if (slot >= 0)
                {
                    fire(crowd, groups, scratch, random, i, static_cast<std::size_t>(slot), range, hasAmmo, moving);
                    if (hasAmmo)
                    {
                        ++report.shots[crowd.group[i]];
                    }
                }
                else if (hasAmmo && agent.rounds[i] < MAGAZINE_SIZE / 2)
                {
                    // 쏠 것이 없을 때 반쯤 빈 탄창은 갈아 둔다.
                    agent.reload[i] = RELOAD_TIME;
                }
            }
        }

        agent.actTime[i] += delta;
        if (agent.state[i] != before)
        {
            agent.actTime[i] = 0.0f;
        }
    }
}

bool SoldierBrain::duty(CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad,
    std::size_t soldier, float speed, float delta)
{
    AgentData& agent = crowd.agent;
    float x = 0.0f;
    float z = 0.0f;
    bool bandaging = false;
    if (medic.duty(crowd, scratch, soldier, delta, x, z, bandaging))
    {
        cover.release(crowd, soldier);
        moveTo(crowd, soldier, x, z, speed);
        agent.state[soldier] = SOLDIER_ADVANCE;
        if (bandaging)
        {
            agent.state[soldier] = SOLDIER_BANDAGE;
        }
        return true;
    }
    if (medic.isTreated(soldier))
    {
        cover.release(crowd, soldier);
        hold(crowd, soldier);
        agent.state[soldier] = SOLDIER_TREATED;
        return true;
    }
    if (agent.radioTime[soldier] > 0.0f)
    {
        hold(crowd, soldier);
        agent.state[soldier] = SOLDIER_RADIO;
        return true;
    }

    // 새 명령: 조장은 무전을 듣고, 조원은 순번대로 조금씩 늦게 움직이기 시작한다.
    const int rank = scratch.teamRank[soldier];
    const float wait = ORDER_LISTEN + static_cast<float>(rank) * ORDER_STAGGER;
    if (agent.role[soldier] != ROLE_FOLLOW || squad.orderAge >= wait || seesAny(crowd, soldier))
    {
        return false;
    }
    hold(crowd, soldier);
    agent.state[soldier] = SOLDIER_IN_POSITION;
    if (rank == 0 && squad.orderAge < ORDER_LISTEN)
    {
        agent.state[soldier] = SOLDIER_LISTEN;
    }
    return true;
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

void SoldierBrain::move(CrowdData& crowd, const GroupData& groups, const NavWorld& nav,
    const CombatScratch& scratch, const SquadState& squad, const SquadTactics& tactics, const FireTeams& teams,
    std::size_t soldier, float delta, bool& moving)
{
    AgentData& agent = crowd.agent;
    const bool wounded = agent.hp[soldier] <= WOUNDED_HP;
    float speed = groups.speed[static_cast<std::size_t>(crowd.group[soldier])];
    float slotX = 0.0f;
    float slotZ = 0.0f;
    if (agent.role[soldier] == ROLE_FOLLOW)
    {
        float pace = 1.0f;
        teams.slotOf(crowd, scratch, soldier, slotX, slotZ, pace);
        speed *= pace;
    }
    else
    {
        tactics.slotOf(crowd, squad, soldier, slotX, slotZ);
    }
    if (wounded && squad.op != SQUAD_ADVANCE)
    {
        // 크게 다친 병사는 교전 중에 분대 중심 뒤쪽으로 물러난다.
        slotX = squad.centerX - std::sin(squad.bearing) * WOUNDED_PULLBACK;
        slotZ = squad.centerZ - std::cos(squad.bearing) * WOUNDED_PULLBACK;
    }
    if (wounded)
    {
        speed *= WOUNDED_SPEED;
    }

    float near = 0.0f;
    const int zombie = nearestVisible(crowd, scratch, soldier, near);
    if (zombie >= 0 && near <= REPOSITION_RANGE && near > BITE_RANGE)
    {
        // 너무 가까이 온 좀비에게서 한 걸음 물러나며 쏜다. 이미 붙잡혔으면 그 자리에서 싸운다.
        cover.release(crowd, soldier);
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
    bool halted = false;
    if (moving && zombie >= 0 && near <= HALT_RANGE && squad.op != SQUAD_RECOVER && !wounded)
    {
        // 가는 길이 보이는 좀비 쪽이면 분대 판단을 기다리지 않고 멈춰서 쏜다.
        const std::size_t z = static_cast<std::size_t>(zombie);
        const float towardX = crowd.x[z] - crowd.x[soldier];
        const float towardZ = crowd.z[z] - crowd.z[soldier];
        halted = dx * towardX + dz * towardZ > 0.0f;
    }

    // 버티는 중(견제, 측면, 진지 확보)이거나 길에서 멈췄으면 가까운 엄폐물로 뛰어가 웅크린다.
    const bool holding = squad.op == SQUAD_FIX || squad.op == SQUAD_FLANK || squad.phase == PHASE_HOLD || halted;
    if (!wounded && holding)
    {
        float coverX = slotX;
        float coverZ = slotZ;
        if (halted)
        {
            coverX = crowd.x[soldier];
            coverZ = crowd.z[soldier];
        }
        if (takeCover(crowd, nav, soldier, coverX, coverZ, speed, delta, moving))
        {
            return;
        }
    }
    else
    {
        cover.release(crowd, soldier);
    }

    if (halted)
    {
        slotX = crowd.x[soldier];
        slotZ = crowd.z[soldier];
        moving = false;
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

bool SoldierBrain::takeCover(CrowdData& crowd, const NavWorld& nav, std::size_t soldier, float slotX, float slotZ,
    float speed, float delta, bool& moving)
{
    AgentData& agent = crowd.agent;
    float threatX = 0.0f;
    float threatZ = 0.0f;
    float threat = 0.0f;
    if (!nearestKnown(crowd, soldier, threatX, threatZ, threat) || threat > COVER_TRIGGER)
    {
        cover.release(crowd, soldier);
        return false;
    }
    if (!cover.seek(crowd, nav, soldier, slotX, slotZ, threatX, threatZ, delta))
    {
        return false;
    }

    const CoverPoint& point = nav.getCover()[static_cast<std::size_t>(agent.coverIndex[soldier])];
    const float dx = point.x - crowd.x[soldier];
    const float dz = point.z - crowd.z[soldier];
    moving = dx * dx + dz * dz > COVER_REACHED * COVER_REACHED;
    if (moving)
    {
        moveTo(crowd, soldier, point.x, point.z, speed * COVER_SPRINT);
        agent.state[soldier] = SOLDIER_TAKE_COVER;
        return true;
    }
    hold(crowd, soldier);
    agent.state[soldier] = SOLDIER_IN_COVER;
    // 쏘지 않을 때도 위협 쪽을 본다. 쏘면 fire()가 표적 쪽으로 다시 돌린다.
    crowd.heading[soldier] = std::atan2(threatX - crowd.x[soldier], threatZ - crowd.z[soldier]);
    return true;
}

void SoldierBrain::notice(CrowdData& crowd, const SquadState& squad, std::size_t soldier, bool moving)
{
    AgentData& agent = crowd.agent;
    const std::uint8_t state = agent.state[soldier];
    if (state != SOLDIER_IN_POSITION && state != SOLDIER_ADVANCE)
    {
        return;
    }

    // 감지: 아무도 안 보다가 방금 좀비가 보이면 움찔하며 그쪽으로 총을 겨눈다.
    bool fresh = false;
    bool settled = false;
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        if (agent.memVisible[slot] == 0)
        {
            continue;
        }
        if (agent.memKnown[slot] <= agent.reaction[soldier])
        {
            fresh = true;
            crowd.heading[soldier] = std::atan2(agent.memX[slot] - crowd.x[soldier], agent.memZ[slot] - crowd.z[soldier]);
        }
        else
        {
            settled = true;
        }
    }
    if (fresh && !settled && agent.alertTime[soldier] <= 0.0f)
    {
        agent.alertTime[soldier] = ALERT_TIME;
    }
    if (agent.alertTime[soldier] > 0.0f)
    {
        agent.state[soldier] = SOLDIER_ALERT;
        return;
    }

    // 탐색: 서 있는데 보이는 좀비가 없고, 사라진 좀비를 기억하거나 분대가 접촉을 알거나
    // 지역을 소탕하는 중이면 두리번거린다. 기억한 좀비가 있으면 그쪽을 본다.
    if (moving || seesAny(crowd, soldier))
    {
        return;
    }
    float x = 0.0f;
    float z = 0.0f;
    float distance = 0.0f;
    if (nearestKnown(crowd, soldier, x, z, distance))
    {
        agent.state[soldier] = SOLDIER_SEARCH;
        crowd.heading[soldier] = std::atan2(x - crowd.x[soldier], z - crowd.z[soldier]);
    }
    else if (!squad.contacts.empty() || squad.phase == PHASE_CLEAR)
    {
        agent.state[soldier] = SOLDIER_SEARCH;
    }
}

bool SoldierBrain::nearestKnown(const CrowdData& crowd, std::size_t soldier, float& x, float& z,
    float& distance) const
{
    const AgentData& agent = crowd.agent;
    bool found = false;
    float bestSq = 0.0f;
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        if (agent.memUid[slot] == NO_UID || confidence(agent, slot) < MEMORY_MIN_CONFIDENCE)
        {
            continue;
        }
        const float dx = agent.memX[slot] - crowd.x[soldier];
        const float dz = agent.memZ[slot] - crowd.z[soldier];
        if (!found || dx * dx + dz * dz < bestSq)
        {
            found = true;
            bestSq = dx * dx + dz * dz;
            x = agent.memX[slot];
            z = agent.memZ[slot];
        }
    }
    distance = std::sqrt(bestSq);
    return found;
}

bool SoldierBrain::seesAny(const CrowdData& crowd, std::size_t soldier) const
{
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        if (crowd.agent.memVisible[soldier * MEMORY_SLOTS + static_cast<std::size_t>(k)] != 0)
        {
            return true;
        }
    }
    return false;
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
    if (agent.state[soldier] == SOLDIER_IN_COVER)
    {
        chance *= COVER_AIM;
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

void SoldierBrain::hold(CrowdData& crowd, std::size_t soldier)
{
    moveTo(crowd, soldier, crowd.x[soldier], crowd.z[soldier], 1.0f);
}

void SoldierBrain::moveTo(CrowdData& crowd, std::size_t soldier, float x, float z, float speed)
{
    crowd.moveX[soldier] = x;
    crowd.moveZ[soldier] = z;
    crowd.moveSpeed[soldier] = speed;
}
