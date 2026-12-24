#include "ruin_solver.hpp"

#include <algorithm>
#include <cmath>

void RuinSolver::begin(const RuinModel& model, RuinBody& body, int modelIndex) const
{
    body.model = modelIndex;
    body.integrity.assign(model.areas.size(), 1.0f);
    body.fallTime.assign(model.areas.size(), -1.0f);
}

bool RuinSolver::hit(const RuinModel& model, RuinSite& site, float x, float y, float z, float radius, float damage,
    float clock) const
{
    RuinBody& body = site.body;
    if (body.collapseTime >= 0.0f)
    {
        return false;
    }
    // 건물 한가운데에 떨어진 폭발도 가장 가까운 벽부터 부순다.
    const float inside = depthInside(site, x, z);
    const float dx = x - site.originX;
    const float dz = z - site.originZ;
    const float localX = (dx * site.cosA - dz * site.sinA) / site.scale;
    const float localZ = (dx * site.sinA + dz * site.cosA) / site.scale;
    const float localY = y / site.scale;
    bool changed = false;
    for (std::size_t t = 0; t < model.areas.size(); ++t)
    {
        const float distance = std::max(0.0f,
            std::hypot(model.centers[t * 3] - localX, model.centers[t * 3 + 1] - localY,
                model.centers[t * 3 + 2] - localZ) * site.scale - inside);
        if (distance >= radius || body.integrity[t] <= 0.0f)
        {
            continue;
        }
        const float share = 1.0f - RUIN_FALLOFF * distance / radius;
        weaken(model, body, t, damage / site.toughness * share * (0.7f + 0.6f * jitter(t)), clock);
        changed = true;
    }
    return changed;
}

bool RuinSolver::step(const RuinModel& model, RuinSite& site, float clock, float delta) const
{
    RuinBody& body = site.body;
    if (body.settled)
    {
        return false;
    }
    if (body.collapseTime >= 0.0f)
    {
        for (std::size_t t = 0; t < body.integrity.size(); ++t)
        {
            if (clock >= body.fallTime[t])
            {
                body.integrity[t] = 0.0f;
            }
        }
        body.settled = clock > body.collapseTime + RUIN_FALL_WAVE + RUIN_SETTLE_TIME;
        return true;
    }
    const float share = brokenShare(model, body);
    if (share >= RUIN_CRITICAL)
    {
        collapse(model, body, clock);
        return true;
    }
    if (share < RUIN_FATIGUE_START)
    {
        return false;
    }
    // 남은 벽이 무게를 나눠 지므로, 많이 부서졌을수록 그리고 이미 금 간 폴리곤일수록 빨리 약해진다.
    const float stress = 0.4f + 0.6f * (share - RUIN_FATIGUE_START) / (RUIN_CRITICAL - RUIN_FATIGUE_START);
    for (std::size_t t = 0; t < body.integrity.size(); ++t)
    {
        const float value = body.integrity[t];
        if (value > 0.0f)
        {
            weaken(model, body, t, RUIN_FATIGUE_RATE * stress * delta * (0.3f + 2.5f * (1.0f - value))
                * (0.5f + jitter(t)), clock);
        }
    }
    return true;
}

float RuinSolver::brokenShare(const RuinModel& model, const RuinBody& body) const
{
    if (model.baseArea <= 0.0f)
    {
        return 0.0f;
    }
    return body.brokenBase / model.baseArea;
}

float RuinSolver::depthInside(const RuinSite& site, float x, float z) const
{
    const float dx = x - site.x;
    const float dz = z - site.z;
    const float gapX = site.halfX - std::abs(dx * site.cosA - dz * site.sinA);
    const float gapZ = site.halfZ - std::abs(dx * site.sinA + dz * site.cosA);
    return std::max(0.0f, std::min(gapX, gapZ));
}

float RuinSolver::distanceTo(const RuinSite& site, float x, float z) const
{
    const float dx = x - site.x;
    const float dz = z - site.z;
    const float gapX = std::max(0.0f, std::abs(dx * site.cosA - dz * site.sinA) - site.halfX);
    const float gapZ = std::max(0.0f, std::abs(dx * site.sinA + dz * site.cosA) - site.halfZ);
    return std::hypot(gapX, gapZ);
}

void RuinSolver::weaken(const RuinModel& model, RuinBody& body, std::size_t triangle, float loss, float clock) const
{
    float& value = body.integrity[triangle];
    value = std::max(0.0f, value - loss);
    if (value > 0.0f)
    {
        return;
    }
    body.fallTime[triangle] = clock + 0.15f * jitter(triangle);
    if (model.centers[triangle * 3 + 1] < model.low + (model.high - model.low) * RUIN_BASE_SHARE)
    {
        body.brokenBase += model.areas[triangle];
    }
}

void RuinSolver::collapse(const RuinModel& model, RuinBody& body, float clock) const
{
    body.collapseTime = clock;
    const float height = std::max(0.1f, model.high - model.low);
    for (std::size_t t = 0; t < body.integrity.size(); ++t)
    {
        if (body.integrity[t] <= 0.0f)
        {
            continue;
        }
        const float level = (model.centers[t * 3 + 1] - model.low) / height;
        body.fallTime[t] = clock + RUIN_FALL_WAVE * (level * 0.85f + 0.15f * jitter(t));
        body.integrity[t] = std::min(body.integrity[t], 0.35f);
    }
}

float RuinSolver::jitter(std::size_t triangle) const
{
    std::uint32_t h = static_cast<std::uint32_t>(triangle) * 2654435761u;
    h ^= h >> 15;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
