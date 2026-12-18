#include "field_medic.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void FieldMedic::update(CrowdData& crowd, const CombatScratch& scratch)
{
    AgentData& agent = crowd.agent;
    treated.assign(crowd.x.size(), 0);
    claimed.assign(crowd.x.size(), 0);

    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (agent.helpUid[i] == NO_UID)
        {
            continue;
        }
        const int patient = patientOf(crowd, scratch, i);
        if (patient < 0)
        {
            agent.helpUid[i] = NO_UID;
            agent.treatTime[i] = 0.0f;
            continue;
        }
        const std::size_t p = static_cast<std::size_t>(patient);
        claimed[p] = 1;
        const float dx = crowd.x[p] - crowd.x[i];
        const float dz = crowd.z[p] - crowd.z[i];
        if (dx * dx + dz * dz <= BANDAGE_REACH * BANDAGE_REACH)
        {
            treated[p] = 1;
        }
    }

    for (std::size_t g = 0; g < scratch.roster.size(); ++g)
    {
        for (const int j : scratch.roster[g])
        {
            const std::size_t p = static_cast<std::size_t>(j);
            if (claimed[p] == 0 && isPatient(crowd, p))
            {
                assign(crowd, scratch, p);
            }
        }
    }
}

bool FieldMedic::isTreated(std::size_t soldier) const
{
    return soldier < treated.size() && treated[soldier] != 0;
}

bool FieldMedic::duty(CrowdData& crowd, const CombatScratch& scratch, std::size_t soldier, float delta, float& x,
    float& z, bool& bandaging)
{
    AgentData& agent = crowd.agent;
    bandaging = false;
    if (agent.helpUid[soldier] == NO_UID)
    {
        return false;
    }
    const int patient = patientOf(crowd, scratch, soldier);
    if (patient < 0)
    {
        agent.helpUid[soldier] = NO_UID;
        agent.treatTime[soldier] = 0.0f;
        return false;
    }

    const std::size_t p = static_cast<std::size_t>(patient);
    const float dx = crowd.x[p] - crowd.x[soldier];
    const float dz = crowd.z[p] - crowd.z[soldier];
    const float distance = std::sqrt(dx * dx + dz * dz);
    if (distance > BANDAGE_REACH)
    {
        // 부상병 바로 옆(조금 앞)에 무릎 꿇을 자리로 간다.
        const float keep = (BANDAGE_REACH * 0.6f) / std::max(0.01f, distance);
        x = crowd.x[p] - dx * keep;
        z = crowd.z[p] - dz * keep;
        return true;
    }

    x = crowd.x[soldier];
    z = crowd.z[soldier];
    bandaging = true;
    crowd.heading[soldier] = std::atan2(dx, dz);
    agent.treatTime[soldier] += delta;
    if (agent.treatTime[soldier] >= BANDAGE_TIME)
    {
        agent.hp[p] = std::min(BANDAGE_MAX_HP, agent.hp[p] + BANDAGE_HEAL);
        agent.helpUid[soldier] = NO_UID;
        agent.treatTime[soldier] = 0.0f;
    }
    return true;
}

bool FieldMedic::isPatient(const CrowdData& crowd, std::size_t soldier) const
{
    const AgentData& agent = crowd.agent;
    return agent.hp[soldier] > 0.0f && agent.hp[soldier] <= WOUNDED_HP && agent.broken[soldier] == 0
        && isSafe(crowd, soldier);
}

bool FieldMedic::isSafe(const CrowdData& crowd, std::size_t soldier) const
{
    const AgentData& agent = crowd.agent;
    for (int k = 0; k < MEMORY_SLOTS; ++k)
    {
        const std::size_t slot = soldier * MEMORY_SLOTS + static_cast<std::size_t>(k);
        if (agent.memVisible[slot] == 0)
        {
            continue;
        }
        const float dx = agent.memX[slot] - crowd.x[soldier];
        const float dz = agent.memZ[slot] - crowd.z[soldier];
        if (dx * dx + dz * dz < MEDIC_SAFE * MEDIC_SAFE)
        {
            return false;
        }
    }
    return true;
}

int FieldMedic::patientOf(const CrowdData& crowd, const CombatScratch& scratch, std::size_t medic) const
{
    const std::uint32_t uid = crowd.agent.helpUid[medic];
    if (uid == NO_UID || uid >= scratch.uidIndex.size())
    {
        return -1;
    }
    const int patient = scratch.uidIndex[uid];
    if (patient < 0 || crowd.group[static_cast<std::size_t>(patient)] != crowd.group[medic]
        || !isPatient(crowd, static_cast<std::size_t>(patient)) || !isSafe(crowd, medic))
    {
        return -1;
    }
    return patient;
}

void FieldMedic::assign(CrowdData& crowd, const CombatScratch& scratch, std::size_t patient)
{
    AgentData& agent = crowd.agent;
    int best = -1;
    float bestSq = MEDIC_RANGE * MEDIC_RANGE;
    for (const int j : scratch.roster[static_cast<std::size_t>(crowd.group[patient])])
    {
        const std::size_t m = static_cast<std::size_t>(j);
        if (m == patient || agent.helpUid[m] != NO_UID || agent.hp[m] <= WOUNDED_HP || agent.broken[m] != 0
            || agent.radioTime[m] > 0.0f || !isSafe(crowd, m))
        {
            continue;
        }
        const float dx = crowd.x[m] - crowd.x[patient];
        const float dz = crowd.z[m] - crowd.z[patient];
        if (dx * dx + dz * dz < bestSq)
        {
            bestSq = dx * dx + dz * dz;
            best = j;
        }
    }
    if (best < 0)
    {
        return;
    }
    agent.helpUid[static_cast<std::size_t>(best)] = agent.uid[patient];
    agent.treatTime[static_cast<std::size_t>(best)] = 0.0f;
    claimed[patient] = 1;
}
