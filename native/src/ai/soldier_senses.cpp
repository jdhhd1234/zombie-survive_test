#include "soldier_senses.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void SoldierSenses::perceive(CrowdData& crowd, const CombatScratch& scratch, std::vector<SquadState>& squads,
    SquadRadio& radio, float delta)
{
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isSoldier[i] == 0)
        {
            continue;
        }
        SquadState& squad = squads[static_cast<std::size_t>(crowd.group[i])];
        fade(crowd.agent, scratch, i, delta);
        look(crowd, scratch, squad, radio.isEnabled(), i);
        reportSeen(crowd, squad, radio, i);
    }
}

void SoldierSenses::fade(AgentData& agent, const CombatScratch& scratch, std::size_t soldier, float delta)
{
    const float forgetAfter = MEMORY_FADE * (1.0f - MEMORY_MIN_CONFIDENCE);
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        const std::uint32_t uid = agent.memUid[slot];
        if (uid == NO_UID)
        {
            continue;
        }
        agent.memSince[slot] += delta;
        agent.memKnown[slot] += delta;
        agent.memReport[slot] += delta;
        agent.memVisible[slot] = 0;
        const bool gone = uid >= scratch.uidIndex.size() || scratch.uidIndex[uid] < 0;
        if (gone || agent.memSince[slot] > forgetAfter)
        {
            agent.memUid[slot] = NO_UID;
        }
    }
}

void SoldierSenses::look(CrowdData& crowd, const CombatScratch& scratch, const SquadState& squad, bool cued,
    std::size_t soldier)
{
    const float sightSq = SIGHT_RANGE * SIGHT_RANGE;
    const float cueSq = FIRE_RANGE * FIRE_RANGE;
    float radius = SIGHT_RANGE;
    if (cued)
    {
        radius = FIRE_RANGE;
    }
    scratch.zombieGrid.query(crowd.x[soldier], crowd.z[soldier], radius, nearby);
    for (const int j : nearby)
    {
        const std::size_t zombie = static_cast<std::size_t>(j);
        if (crowd.agent.hp[zombie] <= 0.0f)
        {
            continue;
        }
        const float dx = crowd.x[zombie] - crowd.x[soldier];
        const float dz = crowd.z[zombie] - crowd.z[soldier];
        const float distanceSq = dx * dx + dz * dz;
        // 시야 밖이라도 분대 보고로 어디를 볼지 알면 사거리까지 찾아낸다.
        const bool seen = distanceSq <= sightSq
            || (cued && distanceSq <= cueSq && isReported(squad, crowd.agent.uid[zombie]));
        if (seen)
        {
            remember(crowd, soldier, zombie);
        }
    }
}

void SoldierSenses::remember(CrowdData& crowd, std::size_t soldier, std::size_t zombie)
{
    AgentData& agent = crowd.agent;
    const std::uint32_t uid = agent.uid[zombie];
    const std::size_t first = soldier * MEMORY_SLOTS;
    std::size_t target = first;
    bool found = false;
    bool empty = false;
    for (int k = 0; k < MEMORY_SLOTS && !found; ++k)
    {
        const std::size_t slot = first + static_cast<std::size_t>(k);
        if (agent.memUid[slot] == uid)
        {
            target = slot;
            found = true;
        }
        else if (!empty && agent.memUid[slot] == NO_UID)
        {
            target = slot;
            empty = true;
        }
    }

    if (!found && !empty)
    {
        // 기억이 가득 찼으면 가장 덜 중요한 좀비와 바꾼다. 새로 본 좀비가 그보다 나을 때만이다.
        float worst = 0.0f;
        for (int k = 0; k < MEMORY_SLOTS; ++k)
        {
            const std::size_t slot = first + static_cast<std::size_t>(k);
            const float score = keepScore(crowd, soldier, slot);
            if (k == 0 || score < worst)
            {
                worst = score;
                target = slot;
            }
        }
        const float dx = crowd.x[zombie] - crowd.x[soldier];
        const float dz = crowd.z[zombie] - crowd.z[soldier];
        const float fresh = SCORE_CONFIDENCE - SCORE_DISTANCE * std::sqrt(dx * dx + dz * dz);
        if (fresh <= worst)
        {
            return;
        }
    }

    if (!found)
    {
        agent.memUid[target] = uid;
        agent.memKnown[target] = 0.0f;
        agent.memReport[target] = REPORT_INTERVAL;
    }
    agent.memX[target] = crowd.x[zombie];
    agent.memZ[target] = crowd.z[zombie];
    agent.memSince[target] = 0.0f;
    agent.memVisible[target] = 1;
}

void SoldierSenses::reportSeen(CrowdData& crowd, SquadState& squad, SquadRadio& radio, std::size_t soldier)
{
    AgentData& agent = crowd.agent;
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        if (agent.memUid[slot] == NO_UID || agent.memVisible[slot] == 0 || agent.memReport[slot] < REPORT_INTERVAL)
        {
            continue;
        }
        radio.report(squad, agent.memUid[slot], agent.memX[slot], agent.memZ[slot]);
        agent.memReport[slot] = 0.0f;
    }
}

bool SoldierSenses::isReported(const SquadState& squad, std::uint32_t uid) const
{
    for (const SquadContact& contact : squad.contacts)
    {
        if (contact.uid == uid)
        {
            return true;
        }
    }
    return false;
}

float SoldierSenses::keepScore(const CrowdData& crowd, std::size_t soldier, std::size_t slot) const
{
    const AgentData& agent = crowd.agent;
    const float confidence = std::max(0.0f, 1.0f - agent.memSince[slot] / MEMORY_FADE);
    const float dx = agent.memX[slot] - crowd.x[soldier];
    const float dz = agent.memZ[slot] - crowd.z[soldier];
    return SCORE_CONFIDENCE * confidence - SCORE_DISTANCE * std::sqrt(dx * dx + dz * dz);
}
