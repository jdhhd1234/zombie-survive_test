#include "body_collider.hpp"

#include <algorithm>
#include <array>
#include <cmath>
#include <cstddef>
#include <limits>

constexpr float BODY_GAP = UNIT_RADIUS * 2.0f;
constexpr float PAIR_SKIN = 0.4f; // 풀어내는 동안 새로 닿을 수 있는 이웃까지 미리 담는다
constexpr float PAIR_CELL = 2.0f;
constexpr int SOLVE_STEPS = 5;
constexpr float DEEP_OVERLAP = UNIT_RADIUS; // 중심이 이보다 가까우면 옆으로도 비켜 푼다
constexpr float DEEP_TWIST = 0.5f;
constexpr float SOLDIER_MOBILITY = 0.25f; // 병사는 버티고 서서 좀비보다 덜 밀린다
constexpr float DETOUR_RANGE = 14.0f;
constexpr float CORNER_GAP = 0.3f;

void BodyCollider::setBodies(const std::vector<NavObstacle>& list)
{
    bodies = list;
}

void BodyCollider::begin(const CrowdData& crowd)
{
    startX = crowd.x;
    startZ = crowd.z;
}

void BodyCollider::resolve(CrowdData& crowd, const NavWorld& nav, float delta)
{
    if (delta <= 0.0f)
    {
        return;
    }
    foundActive(crowd, active);
    for (float& left : crowd.unsettled)
    {
        left = std::max(0.0f, left - delta);
    }
    fillGrid(crowd);
    wakeByObstacles(nav);
    findPairs(crowd);
    for (int step = 0; step < SOLVE_STEPS; ++step)
    {
        separate(crowd);
        for (std::size_t i = 0; i < crowd.x.size(); ++i)
        {
            // 자는 유닛은 밀리지 않는 한 그대로다. 활성 유닛도 첫 풀기에서 벽 밖으로 나오면
            // 다시 밀릴 때까지 검사하지 않는다.
            if (touched[i] == 0 && (step > 0 || active[i] == 0))
            {
                continue;
            }
            if (crowd.kind[i] == UNIT_KIND_FLYBAT)
            {
                continue;
            }
            const float oldX = crowd.x[i];
            const float oldZ = crowd.z[i];
            pushFromBodies(nav, crowd.x[i], crowd.z[i]);
            nav.pushOut(crowd.x[i], crowd.z[i], UNIT_RADIUS);
            if (crowd.x[i] != oldX || crowd.z[i] != oldZ)
            {
                crowd.unsettled[i] = WAKE_TIME;
            }
        }
    }
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const float moved = std::hypot(crowd.x[i] - startX[i], crowd.z[i] - startZ[i]);
        crowd.pace[i] = std::min(crowd.pace[i], moved / delta);
    }
}

void BodyCollider::pushFromBodies(const NavWorld& nav, float& x, float& z) const
{
    for (const NavObstacle& body : bodies)
    {
        nav.pushFromBox(body, x, z, UNIT_RADIUS);
    }
}

void BodyCollider::detour(float x, float z, float& goalX, float& goalZ) const
{
    for (const NavObstacle& body : bodies)
    {
        if (std::hypot(body.x - x, body.z - z) < DETOUR_RANGE && detourAround(body, x, z, goalX, goalZ))
        {
            return;
        }
    }
}

void BodyCollider::foundActive(const CrowdData& crowd, std::vector<std::uint8_t>& active) const
{
    active.assign(crowd.x.size(), 0);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.x[i] != startX[i] || crowd.z[i] != startZ[i] || crowd.unsettled[i] > 0.0f)
        {
            active[i] = 1;
        }
    }
}

void BodyCollider::fillGrid(const CrowdData& crowd)
{
    // 나는 좀비는 땅의 유닛과 부딪히지 않는다.
    everyone.assign(crowd.x.size(), 1);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.kind[i] == UNIT_KIND_FLYBAT)
        {
            everyone[i] = 0;
        }
    }
    grid.build(crowd, everyone, PAIR_CELL);
}

void BodyCollider::wakeByObstacles(const NavWorld& nav)
{
    if (nav.getObstacleCount() != knownObstacles)
    {
        // 어디에 생겼는지 모르므로 이번 한 번만 모두 검사한다.
        knownObstacles = nav.getObstacleCount();
        std::fill(active.begin(), active.end(), std::uint8_t{ 1 });
        return;
    }
    // 유닛마다 차량을 보지 않고, 차량마다 둘레의 유닛만 찾는다.
    for (const NavObstacle& body : bodies)
    {
        grid.query(body.x, body.z, std::hypot(body.halfX, body.halfZ) + BODY_GAP, nearby);
        for (const int unit : nearby)
        {
            active[static_cast<std::size_t>(unit)] = 1;
        }
    }
}

void BodyCollider::findPairs(const CrowdData& crowd)
{
    pairs.clear();
    const float reach = BODY_GAP + PAIR_SKIN;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        // 멈춘 유닛은 이웃을 찾지 않는다. 움직인 이웃이 찾아 준다.
        if (everyone[i] == 0 || active[i] == 0)
        {
            continue;
        }
        grid.query(crowd.x[i], crowd.z[i], reach, nearby);
        for (const int j : nearby)
        {
            const float dx = crowd.x[j] - crowd.x[i];
            const float dz = crowd.z[j] - crowd.z[i];
            // 둘 다 움직였으면 번호가 작은 쪽만 담아 같은 쌍이 두 번 들어가지 않게 한다.
            const bool mine = j > static_cast<int>(i) || active[static_cast<std::size_t>(j)] == 0;
            if (mine && dx * dx + dz * dz < reach * reach)
            {
                pairs.push_back(static_cast<int>(i));
                pairs.push_back(j);
            }
        }
    }
}

void BodyCollider::separate(CrowdData& crowd)
{
    touched.assign(crowd.x.size(), 0);
    for (std::size_t p = 0; p + 1 < pairs.size(); p += 2)
    {
        const std::size_t a = static_cast<std::size_t>(pairs[p]);
        const std::size_t b = static_cast<std::size_t>(pairs[p + 1]);
        float dx = crowd.x[b] - crowd.x[a];
        float dz = crowd.z[b] - crowd.z[a];
        const float distanceSq = dx * dx + dz * dz;
        if (distanceSq >= BODY_GAP * BODY_GAP)
        {
            continue;
        }
        float distance = std::sqrt(distanceSq);
        const float overlap = BODY_GAP - distance;
        if (distance < 0.001f)
        {
            // 완전히 겹치면 방향이 없으므로 유닛마다 다른 쪽으로 흩어진다.
            const float angle = static_cast<float>(crowd.agent.uid[a] % 1024u) * 2.3999632f;
            dx = std::cos(angle);
            dz = std::sin(angle);
            distance = 1.0f;
        }
        else if (distance < DEEP_OVERLAP)
        {
            // 벽이 되미는 방향으로만 겹치면 영영 안 풀리므로 방향을 조금 튼다.
            const float oldX = dx;
            dx = oldX - dz * DEEP_TWIST;
            dz = dz + oldX * DEEP_TWIST;
        }
        const float moveA = mobility(crowd, a);
        const float moveB = mobility(crowd, b);
        const float scale = overlap / (distance * (moveA + moveB));
        touched[a] = 1;
        touched[b] = 1;
        crowd.unsettled[a] = WAKE_TIME;
        crowd.unsettled[b] = WAKE_TIME;
        crowd.x[a] -= dx * scale * moveA;
        crowd.z[a] -= dz * scale * moveA;
        crowd.x[b] += dx * scale * moveB;
        crowd.z[b] += dz * scale * moveB;
    }
}

float BodyCollider::mobility(const CrowdData& crowd, std::size_t unit) const
{
    if (crowd.kind[unit] < UNIT_KIND_ZOMBIE)
    {
        return SOLDIER_MOBILITY;
    }
    return 1.0f;
}

bool BodyCollider::detourAround(const NavObstacle& body, float x, float z, float& goalX, float& goalZ) const
{
    // 상자를 축에 맞춘 지역 좌표로 바꿔 계산한다.
    const float startLocalX = (x - body.x) * body.cosA - (z - body.z) * body.sinA;
    const float startLocalZ = (x - body.x) * body.sinA + (z - body.z) * body.cosA;
    const float goalLocalX = (goalX - body.x) * body.cosA - (goalZ - body.z) * body.sinA;
    const float goalLocalZ = (goalX - body.x) * body.sinA + (goalZ - body.z) * body.cosA;
    const float wallX = body.halfX + UNIT_RADIUS * 0.75f;
    const float wallZ = body.halfZ + UNIT_RADIUS * 0.75f;
    if (!crosses(wallX, wallZ, startLocalX, startLocalZ, goalLocalX, goalLocalZ))
    {
        return false;
    }

    const float cornerX = body.halfX + UNIT_RADIUS + CORNER_GAP;
    const float cornerZ = body.halfZ + UNIT_RADIUS + CORNER_GAP;
    const std::array<float, 4> xs = { cornerX, cornerX, -cornerX, -cornerX };
    const std::array<float, 4> zs = { cornerZ, -cornerZ, -cornerZ, cornerZ };
    float best = std::numeric_limits<float>::max();
    int pick = -1;
    for (std::size_t c = 0; c < xs.size(); ++c)
    {
        const float first = std::hypot(xs[c] - startLocalX, zs[c] - startLocalZ);
        if (first < CORNER_GAP || crosses(wallX, wallZ, startLocalX, startLocalZ, xs[c], zs[c]))
        {
            continue;
        }
        float rest = std::hypot(goalLocalX - xs[c], goalLocalZ - zs[c]);
        if (crosses(wallX, wallZ, xs[c], zs[c], goalLocalX, goalLocalZ))
        {
            // 이 모서리에서도 목표가 안 보이면 이웃 모서리를 하나 더 거친다.
            rest = std::numeric_limits<float>::max();
            for (const std::size_t next : { (c + 1) % 4, (c + 3) % 4 })
            {
                rest = std::min(rest, std::hypot(xs[next] - xs[c], zs[next] - zs[c])
                    + std::hypot(goalLocalX - xs[next], goalLocalZ - zs[next]));
            }
        }
        if (first + rest < best)
        {
            best = first + rest;
            pick = static_cast<int>(c);
        }
    }
    if (pick < 0)
    {
        return false;
    }
    const float localX = xs[static_cast<std::size_t>(pick)];
    const float localZ = zs[static_cast<std::size_t>(pick)];
    goalX = body.x + localX * body.cosA + localZ * body.sinA;
    goalZ = body.z - localX * body.sinA + localZ * body.cosA;
    return true;
}

bool BodyCollider::crosses(float halfX, float halfZ, float ax, float az, float bx, float bz) const
{
    float enter = 0.0f;
    float leave = 1.0f;
    const std::array<float, 2> from = { ax, az };
    const std::array<float, 2> to = { bx, bz };
    const std::array<float, 2> half = { halfX, halfZ };
    for (std::size_t axis = 0; axis < half.size(); ++axis)
    {
        const float step = to[axis] - from[axis];
        if (std::abs(step) < 0.0001f)
        {
            if (std::abs(from[axis]) >= half[axis])
            {
                return false;
            }
            continue;
        }
        const float first = (-half[axis] - from[axis]) / step;
        const float second = (half[axis] - from[axis]) / step;
        enter = std::max(enter, std::min(first, second));
        leave = std::min(leave, std::max(first, second));
    }
    return enter < leave;
}
