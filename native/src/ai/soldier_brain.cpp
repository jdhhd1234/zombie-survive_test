#include "soldier_brain.hpp"
#include "combat_tuning.hpp"
#include "command_data.hpp"

#include <algorithm>
#include <array>
#include <cmath>

void SoldierBrain::update(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    CombatRandom& random, bool hasAmmo, float delta, CombatReport& report)
{
    AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 이번 단계에 좀비에게 쓰러진 병사는 쏘지 못한다.
        if (scratch.isSoldier[i] == 0 || agent.hp[i] <= 0.0f)
        {
            continue;
        }

        const int nearest = feelFear(crowd, scratch, i, delta);
        chooseStance(crowd, groups, scratch, i, nearest);

        agent.cooldown[i] = std::max(0.0f, agent.cooldown[i] - delta);
        if (agent.reload[i] > 0.0f)
        {
            agent.reload[i] -= delta;
            if (agent.reload[i] <= 0.0f)
            {
                agent.reload[i] = 0.0f;
                agent.rounds[i] = MAGAZINE_SIZE;
            }
            clearIntent(crowd, i);
            agent.wantCover[i] = 0;
            continue;
        }
        // 공황에 빠진 병사는 쏘지도 말하지도 않고 달아나기만 한다.
        if (agent.panic[i] != 0)
        {
            clearIntent(crowd, i);
            agent.wantCover[i] = 0;
            continue;
        }
        if (!hasAmmo)
        {
            agent.wantCover[i] = 0;
        }
        else if (tryCoveredReload(crowd, scratch, i))
        {
            continue;
        }
        // 쿨다운 중에도 의도는 남겨 둔다. 다음 몇 발도 같은 좀비를 쏠 것이기 때문이다.
        if (agent.cooldown[i] > 0.0f)
        {
            continue;
        }

        float range = MELEE_RANGE;
        if (hasAmmo)
        {
            range = FIRE_RANGE;
        }
        float distance = 0.0f;
        const int target = pickTarget(crowd, scratch, i, range, distance);
        if (target < 0)
        {
            clearIntent(crowd, i);
            // 조용할 때 반쯤 빈 탄창은 혼자서도 갈아 둔다.
            if (hasAmmo && agent.rounds[i] < MAGAZINE_SIZE / 2)
            {
                agent.reload[i] = RELOAD_TIME;
                agent.wantCover[i] = 0;
            }
            continue;
        }

        fire(crowd, groups, random, i, target, distance, range, hasAmmo);
        if (hasAmmo)
        {
            ++report.shots[crowd.group[i]];
        }
    }
}

int SoldierBrain::feelFear(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float delta)
{
    AgentData& agent = crowd.agent;
    const float selfX = crowd.x[soldier];
    const float selfZ = crowd.z[soldier];
    const float fearSq = FEAR_RADIUS * FEAR_RADIUS;
    const float crowdSq = HELP_TRIGGER * HELP_TRIGGER;
    const float grabSq = HELP_GRAB * HELP_GRAB;

    int handled = 0;
    int unhandled = 0;
    int crowding = 0;
    bool grabbed = false;
    float nearestSq = HOLD_RADIUS * HOLD_RADIUS;
    int nearest = -1;
    scratch.zombieGrid.query(selfX, selfZ, HOLD_RADIUS, nearby);
    for (const int j : nearby)
    {
        if (agent.hp[j] <= 0.0f)
        {
            continue;
        }
        const float dx = crowd.x[j] - selfX;
        const float dz = crowd.z[j] - selfZ;
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq < nearestSq)
        {
            nearestSq = distanceSq;
            nearest = j;
        }
        if (distanceSq <= crowdSq)
        {
            ++crowding;
        }
        if (distanceSq <= grabSq)
        {
            grabbed = true;
        }
        if (distanceSq > fearSq)
        {
            continue;
        }
        // 동료가 쏘고 있다고 들은 좀비는 덜 무섭다. 듣지 못하면 모두 내 몫이다.
        if (heardClaims(crowd, scratch, soldier, agent.uid[j]) > 0.0f)
        {
            ++handled;
        }
        else
        {
            ++unhandled;
        }
    }

    const float rise = STRESS_HANDLED * static_cast<float>(std::min(handled, FEAR_ZOMBIE_CAP))
        + STRESS_UNHANDLED * static_cast<float>(std::min(unhandled, FEAR_ZOMBIE_CAP));
    agent.stress[soldier] = std::clamp(agent.stress[soldier] + (rise - STRESS_DECAY) * delta, 0.0f, STRESS_MAX);
    if (agent.stress[soldier] >= PANIC_ENTER)
    {
        agent.panic[soldier] = 1;
    }
    else if (agent.stress[soldier] <= PANIC_LEAVE)
    {
        agent.panic[soldier] = 0;
    }

    // 둘러싸였거나 물리는 중이면 내 위치로 지원을 요청한다. 동료가 중계한 요청보다 먼저다.
    if (agent.panic[soldier] == 0 && (crowding >= 2 || grabbed))
    {
        agent.helpX[soldier] = selfX;
        agent.helpZ[soldier] = selfZ;
        agent.helpHops[soldier] = static_cast<std::uint8_t>(HELP_HOPS);
    }
    return nearest;
}

void SoldierBrain::chooseStance(CrowdData& crowd, const GroupData& groups, const CombatScratch& scratch,
    std::size_t soldier, int nearest)
{
    if (nearest < 0)
    {
        // 주변이 조용하면 내가 받은 명령의 자리로 간다.
        followOrder(crowd, groups, soldier);
        return;
    }

    const AgentData& board = scratch.board;
    const std::size_t zombie = static_cast<std::size_t>(nearest);
    const float toZombieX = crowd.x[zombie] - crowd.x[soldier];
    const float toZombieZ = crowd.z[zombie] - crowd.z[soldier];
    const float distance = std::sqrt(toZombieX * toZombieX + toZombieZ * toZombieZ);
    const bool panicking = crowd.agent.panic[soldier] != 0;

    if (panicking && distance <= FLEE_TRIGGER)
    {
        // 말이 통하는 동료 중 좀비에게서 가장 먼 동료 쪽으로 달아난다. 그런 동료가 없으면 좀비 반대쪽이다.
        float dirX = -toZombieX;
        float dirZ = -toZombieZ;
        float havenSq = distance * distance;
        for (int k = 0; k < LINK_SLOTS; ++k)
        {
            const int j = scratch.partner[soldier * LINK_SLOTS + static_cast<std::size_t>(k)];
            if (j < 0 || board.panic[static_cast<std::size_t>(j)] != 0)
            {
                continue;
            }
            const std::size_t mate = static_cast<std::size_t>(j);
            const float mx = crowd.x[mate] - crowd.x[zombie];
            const float mz = crowd.z[mate] - crowd.z[zombie];
            if (mx * mx + mz * mz > havenSq)
            {
                havenSq = mx * mx + mz * mz;
                dirX = crowd.x[mate] - crowd.x[soldier];
                dirZ = crowd.z[mate] - crowd.z[soldier];
            }
        }
        const float length = std::max(0.01f, std::sqrt(dirX * dirX + dirZ * dirZ));
        crowd.moveX[soldier] = crowd.x[soldier] + dirX / length * FLEE_DISTANCE;
        crowd.moveZ[soldier] = crowd.z[soldier] + dirZ / length * FLEE_DISTANCE;
        crowd.moveSpeed[soldier] = FLEE_SPEED;
        return;
    }

    // 전진 임무로 좀비 쪽으로 가는 중이면 멈춰서 쏜다. 정지 임무는 벌려 설 자리로, 후퇴 임무는 걸으면서 쏜다.
    float goalX = 0.0f;
    float goalZ = 0.0f;
    goalOf(crowd, groups, soldier, goalX, goalZ);
    const float toGoalX = goalX - crowd.x[soldier];
    const float toGoalZ = goalZ - crowd.z[soldier];
    const bool advancing = crowd.agent.orderMission[soldier] == MISSION_ADVANCE
        && toGoalX * toGoalX + toGoalZ * toGoalZ > 0.25f && toGoalX * toZombieX + toGoalZ * toZombieZ > 0.0f;
    if (panicking || advancing)
    {
        crowd.moveX[soldier] = crowd.x[soldier];
        crowd.moveZ[soldier] = crowd.z[soldier];
        crowd.moveSpeed[soldier] = FLEE_SPEED;
        return;
    }
    followOrder(crowd, groups, soldier);
}

void SoldierBrain::followOrder(CrowdData& crowd, const GroupData& groups, std::size_t soldier)
{
    // 명령을 한 번도 받지 못한 병사는 처음 선 대열을 따른다.
    if (crowd.agent.orderId[soldier] == 0)
    {
        crowd.moveSpeed[soldier] = 0.0f;
        return;
    }
    float goalX = 0.0f;
    float goalZ = 0.0f;
    goalOf(crowd, groups, soldier, goalX, goalZ);
    crowd.moveX[soldier] = goalX;
    crowd.moveZ[soldier] = goalZ;
    crowd.moveSpeed[soldier] = groups.speed[crowd.group[soldier]];
}

bool SoldierBrain::tryCoveredReload(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier)
{
    AgentData& agent = crowd.agent;
    if (agent.rounds[soldier] > LOW_ROUNDS)
    {
        agent.wantCover[soldier] = 0;
        return false;
    }

    // 요청은 다음 단계에 이웃이 듣고, 수락은 그다음 단계에 내가 듣는다.
    agent.wantCover[soldier] = 1;
    const AgentData& board = scratch.board;
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        const std::size_t link = soldier * LINK_SLOTS + static_cast<std::size_t>(k);
        const int j = scratch.partner[link];
        if (j < 0 || scratch.trusted[link] == 0 || board.panic[static_cast<std::size_t>(j)] != 0)
        {
            continue;
        }
        if (board.coverFor[static_cast<std::size_t>(j)] == agent.uid[soldier])
        {
            agent.reload[soldier] = RELOAD_TIME;
            agent.wantCover[soldier] = 0;
            clearIntent(crowd, soldier);
            return true;
        }
    }
    return false;
}

int SoldierBrain::pickTarget(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
    float range, float& distance)
{
    const AgentData& agent = crowd.agent;
    const float rangeSq = range * range;
    const float helpSq = HELP_RADIUS * HELP_RADIUS;
    const float coverSq = COVER_RADIUS * COVER_RADIUS;
    const bool helping = agent.helpHops[soldier] > 0;
    const int covered = indexOf(scratch, agent.coverFor[soldier]);

    float bestScore = 0.0f;
    int best = -1;
    // 쏠 수 있는 좀비는 내가 아는 좀비뿐이다. 혼자면 본 것만, 연결돼 있으면 동료가 본 것도 안다.
    for (int k = 0; k < CONTACT_SLOTS; ++k)
    {
        const std::uint32_t uid = agent.contactUid[soldier * CONTACT_SLOTS + static_cast<std::size_t>(k)];
        const int j = indexOf(scratch, uid);
        if (j < 0 || scratch.isZombie[j] == 0 || agent.hp[j] <= 0.0f)
        {
            continue;
        }
        const float dx = crowd.x[j] - crowd.x[soldier];
        const float dz = crowd.z[j] - crowd.z[soldier];
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq > rangeSq)
        {
            continue;
        }

        const float own = std::sqrt(distanceSq);
        float score = own;
        if (helping)
        {
            const float hx = crowd.x[j] - agent.helpX[soldier];
            const float hz = crowd.z[j] - agent.helpZ[soldier];
            if (hx * hx + hz * hz <= helpSq)
            {
                score -= HELP_PRIORITY;
            }
        }
        if (covered >= 0)
        {
            const float cx = crowd.x[j] - crowd.x[covered];
            const float cz = crowd.z[j] - crowd.z[covered];
            if (cx * cx + cz * cz <= coverSq)
            {
                score -= COVER_PRIORITY;
            }
        }
        if (heardClaims(crowd, scratch, soldier, uid) >= agent.hp[j])
        {
            score += OVERKILL_PENALTY;
        }
        if (best < 0 || score < bestScore)
        {
            bestScore = score;
            best = j;
            distance = own;
        }
    }
    return best;
}

void SoldierBrain::fire(CrowdData& crowd, const GroupData& groups, CombatRandom& random, std::size_t soldier,
    int target, float distance, float range, bool hasAmmo)
{
    AgentData& agent = crowd.agent;
    const std::size_t zombie = static_cast<std::size_t>(target);
    float chance = BASE_HIT * (1.0f - RANGE_FALLOFF * distance / range) * groups.skill[crowd.group[soldier]];
    chance *= 1.0f - STRESS_AIM_LOSS * std::min(agent.stress[soldier], 1.0f);
    if (isMoving(crowd, groups, soldier))
    {
        chance *= MOVING_AIM;
    }
    if (!hasAmmo)
    {
        chance *= NO_AMMO_AIM;
    }

    crowd.heading[soldier] = std::atan2(crowd.x[zombie] - crowd.x[soldier], crowd.z[zombie] - crowd.z[soldier]);
    agent.cooldown[soldier] = FIRE_INTERVAL * (0.85f + 0.3f * random.next());
    agent.intentUid[soldier] = agent.uid[zombie];
    agent.intentDamage[soldier] = HIT_DAMAGE * chance * INTENT_SHOTS;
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
        agent.wantCover[soldier] = 0;
        clearIntent(crowd, soldier);
    }
}

float SoldierBrain::heardClaims(const CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier,
    std::uint32_t zombieUid) const
{
    if (crowd.agent.panic[soldier] != 0)
    {
        return 0.0f;
    }

    const AgentData& board = scratch.board;
    const std::uint32_t self = crowd.agent.uid[soldier];
    // 같은 병사의 의도를 두 이웃에게서 들으면 한 번만 센다.
    std::array<std::uint32_t, LINK_SLOTS * RELAY_SLOTS> counted{};
    std::size_t countedSize = 0;
    float total = 0.0f;
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        const std::size_t link = soldier * LINK_SLOTS + static_cast<std::size_t>(k);
        const int j = scratch.partner[link];
        if (j < 0 || scratch.trusted[link] == 0 || board.panic[static_cast<std::size_t>(j)] != 0)
        {
            continue;
        }
        const std::size_t from = static_cast<std::size_t>(j);
        if (board.intentUid[from] == zombieUid)
        {
            total += board.intentDamage[from];
        }
        for (int r = 0; r < RELAY_SLOTS; ++r)
        {
            const std::size_t slot = from * RELAY_SLOTS + static_cast<std::size_t>(r);
            const std::uint32_t source = board.relaySource[slot];
            if (board.relayUid[slot] != zombieUid || source == self || isLinkedTo(crowd, soldier, source))
            {
                continue;
            }
            const auto end = counted.begin() + static_cast<std::ptrdiff_t>(countedSize);
            if (std::find(counted.begin(), end, source) != end)
            {
                continue;
            }
            counted[countedSize] = source;
            ++countedSize;
            total += board.relayDamage[slot];
        }
    }
    return total;
}

bool SoldierBrain::isLinkedTo(const CrowdData& crowd, std::size_t soldier, std::uint32_t uid) const
{
    for (int k = 0; k < LINK_SLOTS; ++k)
    {
        if (crowd.agent.linkUid[soldier * LINK_SLOTS + static_cast<std::size_t>(k)] == uid)
        {
            return true;
        }
    }
    return false;
}

int SoldierBrain::indexOf(const CombatScratch& scratch, std::uint32_t uid) const
{
    if (uid == NO_UID || uid >= scratch.uidIndex.size())
    {
        return -1;
    }
    return scratch.uidIndex[uid];
}

void SoldierBrain::clearIntent(CrowdData& crowd, std::size_t soldier)
{
    crowd.agent.intentUid[soldier] = NO_UID;
    crowd.agent.intentDamage[soldier] = 0.0f;
}

void SoldierBrain::goalOf(const CrowdData& crowd, const GroupData& groups, std::size_t soldier, float& goalX,
    float& goalZ) const
{
    const AgentData& agent = crowd.agent;
    if (agent.orderId[soldier] == 0)
    {
        const int group = crowd.group[soldier];
        goalX = groups.targetX[group] + crowd.offsetX[soldier];
        goalZ = groups.targetZ[group] + crowd.offsetZ[soldier];
        return;
    }
    const float scale = agent.orderScale[soldier];
    if (agent.orderMission[soldier] != MISSION_HOLD)
    {
        goalX = agent.orderX[soldier] + crowd.offsetX[soldier] * scale;
        goalZ = agent.orderZ[soldier] + crowd.offsetZ[soldier] * scale;
        return;
    }
    // 정지 임무: 내 대열 자리를 위협 방향 기준으로 나눠, 옆으로는 벌리고 앞뒤로는 좁힌다.
    const float bearing = agent.orderBearing[soldier];
    const float rightX = std::cos(bearing);
    const float rightZ = -std::sin(bearing);
    const float aheadX = std::sin(bearing);
    const float aheadZ = std::cos(bearing);
    const float side = (crowd.offsetX[soldier] * rightX + crowd.offsetZ[soldier] * rightZ) * scale;
    const float ahead = (crowd.offsetX[soldier] * aheadX + crowd.offsetZ[soldier] * aheadZ)
        * agent.orderDepth[soldier];
    goalX = agent.orderX[soldier] + rightX * side + aheadX * ahead;
    goalZ = agent.orderZ[soldier] + rightZ * side + aheadZ * ahead;
}

bool SoldierBrain::isMoving(const CrowdData& crowd, const GroupData& groups, std::size_t soldier) const
{
    float goalX = 0.0f;
    float goalZ = 0.0f;
    goalOf(crowd, groups, soldier, goalX, goalZ);
    if (crowd.moveSpeed[soldier] > 0.0f)
    {
        goalX = crowd.moveX[soldier];
        goalZ = crowd.moveZ[soldier];
    }
    const float dx = goalX - crowd.x[soldier];
    const float dz = goalZ - crowd.z[soldier];
    return dx * dx + dz * dz > 0.25f;
}
