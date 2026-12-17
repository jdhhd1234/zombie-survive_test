#include "soldier_brain.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SoldierBrain::update(CrowdData& crowd, const GroupData& groups, CombatScratch& scratch, CombatRandom& random,
    bool hasAmmo, float delta, CombatReport& report)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 이번 단계에 좀비에게 쓰러진 병사는 쏘지 못한다.
        if (scratch.isSoldier[i] == 0 || crowd.hp[i] <= 0.0f)
        {
            continue;
        }

        feelFear(crowd, scratch, i, delta);
        const int group = crowd.group[i];
        ++report.members[group];
        report.allySum[group] += scratch.allies[i];
        report.panicking[group] += crowd.panic[i];

        crowd.cooldown[i] = std::max(0.0f, crowd.cooldown[i] - delta);
        if (crowd.reload[i] > 0.0f)
        {
            crowd.reload[i] -= delta;
            if (crowd.reload[i] <= 0.0f)
            {
                crowd.reload[i] = 0.0f;
                crowd.rounds[i] = MAGAZINE_SIZE;
            }
            continue;
        }
        // 공황에 빠진 병사는 쏘지 않고 달아나기만 한다.
        if (crowd.cooldown[i] > 0.0f || crowd.panic[i] != 0)
        {
            continue;
        }

        // 동료와 함께 있어야 누가 무엇을 쏘는지 나눌 수 있다.
        const bool informed = scratch.allies[i] >= SHARE_MIN_ALLIES;
        float range = MELEE_RANGE;
        if (hasAmmo)
        {
            range = FIRE_RANGE;
        }
        float distance = 0.0f;
        const int target = pickTarget(crowd, scratch, i, range, informed, distance);
        if (target < 0)
        {
            // 조용할 때 반쯤 빈 탄창을 갈아 두는 것도 함께 훈련된 병사만 한다.
            if (informed && hasAmmo && crowd.rounds[i] < MAGAZINE_SIZE / 2)
            {
                crowd.reload[i] = RELOAD_TIME;
            }
            continue;
        }

        fire(crowd, groups, scratch, random, i, target, distance, range, hasAmmo);
        if (hasAmmo)
        {
            ++report.shots[group];
        }
    }
}

void SoldierBrain::feelFear(CrowdData& crowd, CombatScratch& scratch, std::size_t soldier, float delta)
{
    const float radiusSq = FEAR_RADIUS * FEAR_RADIUS;
    int close = 0;
    float nearestSq = HOLD_RADIUS * HOLD_RADIUS;
    int nearest = -1;
    scratch.zombieGrid.query(crowd.x[soldier], crowd.z[soldier], HOLD_RADIUS, scratch.nearby);
    for (const int j : scratch.nearby)
    {
        const float dx = crowd.x[j] - crowd.x[soldier];
        const float dz = crowd.z[j] - crowd.z[soldier];
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq <= radiusSq)
        {
            ++close;
        }
        if (distanceSq < nearestSq)
        {
            nearestSq = distanceSq;
            nearest = j;
        }
    }

    // 같은 수의 좀비라도 곁에 동료가 많으면 덜 무섭다.
    const float allies = static_cast<float>(scratch.allies[soldier]);
    const float rise = STRESS_PER_ZOMBIE * static_cast<float>(std::min(close, FEAR_ZOMBIE_CAP))
        * FEAR_SHARE / (FEAR_SHARE + allies);
    const float calm = STRESS_DECAY + STRESS_DECAY_PER_ALLY * allies;
    crowd.stress[soldier] = std::clamp(crowd.stress[soldier] + (rise - calm) * delta, 0.0f, STRESS_MAX);

    if (crowd.stress[soldier] >= PANIC_ENTER)
    {
        crowd.panic[soldier] = 1;
    }
    else if (crowd.stress[soldier] <= PANIC_LEAVE)
    {
        crowd.panic[soldier] = 0;
    }

    const float distance = std::sqrt(nearestSq);
    if (nearest < 0)
    {
        // 주변이 조용하면 대열 자리로 돌아가 명령을 이어간다.
        crowd.moveSpeed[soldier] = 0.0f;
        return;
    }
    if (crowd.panic[soldier] == 0 || distance > FLEE_TRIGGER)
    {
        // 좀비가 가까우면 걸음을 멈추고 그 자리에서 쏜다.
        crowd.moveX[soldier] = crowd.x[soldier];
        crowd.moveZ[soldier] = crowd.z[soldier];
        crowd.moveSpeed[soldier] = FLEE_SPEED;
        return;
    }

    // 가장 가까운 좀비 반대쪽으로 달아난다. 대열로 돌아가는 건 진정된 뒤다.
    const float away = FLEE_DISTANCE / std::max(0.01f, distance);
    crowd.moveX[soldier] = crowd.x[soldier] - (crowd.x[nearest] - crowd.x[soldier]) * away;
    crowd.moveZ[soldier] = crowd.z[soldier] - (crowd.z[nearest] - crowd.z[soldier]) * away;
    crowd.moveSpeed[soldier] = FLEE_SPEED;
}

int SoldierBrain::pickTarget(const CrowdData& crowd, CombatScratch& scratch, std::size_t soldier, float range,
    bool informed, float& distance)
{
    const float rangeSq = range * range;
    float bestScore = 0.0f;
    int best = -1;
    scratch.zombieGrid.query(crowd.x[soldier], crowd.z[soldier], range, scratch.nearby);
    for (const int j : scratch.nearby)
    {
        const float dx = crowd.x[j] - crowd.x[soldier];
        const float dz = crowd.z[j] - crowd.z[soldier];
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq > rangeSq || crowd.hp[j] <= 0.0f)
        {
            continue;
        }

        const float own = std::sqrt(distanceSq);
        float score = own;
        if (informed)
        {
            // 나와 가까운지보다 누구에게든 가장 가까이 붙은 좀비가 먼저다.
            float threat = own;
            if (scratch.threatTarget[j] >= 0)
            {
                threat = scratch.threatDist[j];
            }
            score = SELF_DISTANCE_WEIGHT * own + threat;
            if (scratch.claimed[j] >= crowd.hp[j])
            {
                score += OVERKILL_PENALTY;
            }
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

void SoldierBrain::fire(CrowdData& crowd, const GroupData& groups, CombatScratch& scratch, CombatRandom& random,
    std::size_t soldier, int target, float distance, float range, bool hasAmmo)
{
    const int group = crowd.group[soldier];
    const float callout = std::min(CALLOUT_BONUS * static_cast<float>(scratch.allies[soldier]), CALLOUT_MAX);
    float chance = (BASE_HIT + callout) * (1.0f - RANGE_FALLOFF * distance / range) * groups.skill[group];
    chance *= 1.0f - STRESS_AIM_LOSS * std::min(crowd.stress[soldier], 1.0f);
    if (isMoving(crowd, groups, soldier))
    {
        chance *= MOVING_AIM;
    }
    if (!hasAmmo)
    {
        chance *= NO_AMMO_AIM;
    }

    crowd.heading[soldier] = std::atan2(crowd.x[target] - crowd.x[soldier], crowd.z[target] - crowd.z[soldier]);
    crowd.cooldown[soldier] = FIRE_INTERVAL * (0.85f + 0.3f * random.next());
    scratch.claimed[target] += HIT_DAMAGE * chance;
    if (random.next() < chance)
    {
        crowd.hp[target] -= HIT_DAMAGE;
        crowd.stagger[target] = STAGGER_TIME;
        crowd.aggro[target] = 1;
    }

    if (!hasAmmo)
    {
        return;
    }
    --crowd.rounds[soldier];
    if (crowd.rounds[soldier] <= 0)
    {
        crowd.reload[soldier] = RELOAD_TIME;
    }
    else if (crowd.rounds[soldier] <= TACTICAL_RELOAD_ROUNDS && scratch.coverAllies[soldier] >= COVER_MIN_ALLIES)
    {
        // 엄호해 줄 동료가 있으니 탄창이 비기 전에 미리 갈아 끼운다.
        crowd.reload[soldier] = RELOAD_TIME;
    }
}

bool SoldierBrain::isMoving(const CrowdData& crowd, const GroupData& groups, std::size_t soldier) const
{
    const int group = crowd.group[soldier];
    float goalX = groups.targetX[group] + crowd.offsetX[soldier];
    float goalZ = groups.targetZ[group] + crowd.offsetZ[soldier];
    if (crowd.moveSpeed[soldier] > 0.0f)
    {
        goalX = crowd.moveX[soldier];
        goalZ = crowd.moveZ[soldier];
    }
    const float dx = goalX - crowd.x[soldier];
    const float dz = goalZ - crowd.z[soldier];
    return dx * dx + dz * dz > 0.25f;
}
