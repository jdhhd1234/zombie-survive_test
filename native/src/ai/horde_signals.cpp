#include "horde_signals.hpp"
#include "combat_tuning.hpp"

#include <algorithm>
#include <cmath>

void HordeSignals::age(CrowdData& crowd, const CombatScratch& scratch, float delta)
{
    AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isZombie[i] == 0)
        {
            continue;
        }
        agent.shoutTimer[i] = std::max(0.0f, agent.shoutTimer[i] - delta);
        if (agent.leadTime[i] <= 0.0f)
        {
            continue;
        }
        agent.leadTime[i] = std::max(0.0f, agent.leadTime[i] - delta);
        if (agent.leadTime[i] <= 0.0f && scratch.threatTarget[i] < 0)
        {
            agent.aggro[i] = 0; // 정보가 다 낡으면 그 자리에서 멈춘다
        }
    }
}

void HordeSignals::spot(CrowdData& crowd, const CombatScratch& scratch)
{
    AgentData& agent = crowd.agent;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const int target = scratch.threatTarget[i];
        if (scratch.isZombie[i] != 0 && scratch.vehicleTarget[i] >= 0)
        {
            learn(agent, i, scratch.vehicleX[i], scratch.vehicleZ[i], LEAD_MEMORY, 0);
            continue;
        }
        if (scratch.isZombie[i] == 0 || target < 0)
        {
            continue;
        }
        learn(agent, i, crowd.x[target], crowd.z[target], LEAD_MEMORY, 0);
    }
}

void HordeSignals::hearShots(CrowdData& crowd, CombatScratch& scratch, CombatRandom& random,
    const std::vector<float>& shotEvents)
{
    AgentData& agent = crowd.agent;
    const float radiusSq = HEAR_RADIUS * HEAR_RADIUS;
    for (std::size_t e = 0; e + SHOT_EVENT_FIELDS <= shotEvents.size(); e += SHOT_EVENT_FIELDS)
    {
        const float shotX = shotEvents[e];
        const float shotZ = shotEvents[e + 1];
        scratch.zombieGrid.query(shotX, shotZ, HEAR_RADIUS, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            const std::size_t zombie = static_cast<std::size_t>(j);
            if (agent.hp[zombie] <= 0.0f || knowsBetter(agent, zombie, LEAD_MEMORY - LEAD_REFRESH))
            {
                continue;
            }
            const float dx = crowd.x[zombie] - shotX;
            const float dz = crowd.z[zombie] - shotZ;
            const float distanceSq = dx * dx + dz * dz;
            if (distanceSq > radiusSq)
            {
                continue;
            }
            // 멀리서 들을수록 짐작이 빗나간다.
            const float error = std::sqrt(distanceSq) * HEAR_ERROR * random.next();
            const float angle = random.next() * 6.2831853f;
            learn(agent, zombie, shotX + std::cos(angle) * error, shotZ + std::sin(angle) * error,
                LEAD_MEMORY, 0);
        }
    }
}

void HordeSignals::relay(CrowdData& crowd, CombatScratch& scratch, CombatRandom& random, CombatReport& report)
{
    AgentData& agent = crowd.agent;
    shouters.clear();
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (scratch.isZombie[i] != 0 && agent.leadTime[i] > 0.0f && agent.shoutTimer[i] <= 0.0f
            && agent.leadHops[i] < MAX_SHOUT_HOPS)
        {
            shouters.push_back(static_cast<int>(i));
        }
    }

    const float radiusSq = SHOUT_RADIUS * SHOUT_RADIUS;
    for (const int s : shouters)
    {
        const std::size_t shouter = static_cast<std::size_t>(s);
        agent.shoutTimer[shouter] = SHOUT_COOLDOWN;
        report.shoutEvents.insert(report.shoutEvents.end(), { crowd.x[shouter], crowd.z[shouter] });

        const float passed = agent.leadTime[shouter] * RELAY_DECAY;
        const std::uint8_t hops = static_cast<std::uint8_t>(agent.leadHops[shouter] + 1);
        scratch.zombieGrid.query(crowd.x[shouter], crowd.z[shouter], SHOUT_RADIUS, scratch.nearby);
        for (const int j : scratch.nearby)
        {
            const std::size_t listener = static_cast<std::size_t>(j);
            if (listener == shouter || agent.hp[listener] <= 0.0f || knowsBetter(agent, listener, passed))
            {
                continue;
            }
            const float dx = crowd.x[listener] - crowd.x[shouter];
            const float dz = crowd.z[listener] - crowd.z[shouter];
            if (dx * dx + dz * dz > radiusSq)
            {
                continue;
            }
            const float angle = random.next() * 6.2831853f;
            const float error = RELAY_ERROR * random.next();
            learn(agent, listener, agent.leadX[shouter] + std::cos(angle) * error,
                agent.leadZ[shouter] + std::sin(angle) * error, passed, hops);
            // 전해 들은 좀비는 잠깐 뒤에 다시 울부짖는다. 그래서 신호가 파도처럼 번진다.
            agent.shoutTimer[listener] = std::max(agent.shoutTimer[listener], SHOUT_DELAY);
        }
    }
}

void HordeSignals::learn(AgentData& agent, std::size_t zombie, float x, float z, float time, std::uint8_t hops)
{
    agent.leadX[zombie] = x;
    agent.leadZ[zombie] = z;
    agent.leadTime[zombie] = time;
    agent.leadHops[zombie] = hops;
    agent.aggro[zombie] = 1;
}

bool HordeSignals::knowsBetter(const AgentData& agent, std::size_t zombie, float time) const
{
    return agent.leadTime[zombie] >= time;
}
