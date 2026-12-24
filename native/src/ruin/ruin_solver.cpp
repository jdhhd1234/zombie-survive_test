#include "ruin_solver.hpp"

#include <algorithm>
#include <cmath>

constexpr float MIN_DESIGN = 0.05f;
constexpr float MAX_OVERLOAD = 5.0f; // 하중 비율의 상한. 피로가 한 번에 튀지 않게 한다
constexpr float NOTHING_LEFT = 0.001f;

void RuinSolver::measure(RuinModel& model) const
{
    RuinBody body;
    std::vector<RuinRelease> released;
    begin(model, body, 0);
    findSupport(model.frame, body, released);
    const std::vector<float> loads = carry(model.frame, body);
    for (std::size_t node = 0; node < loads.size(); ++node)
    {
        const int column = model.frame.columnOf[node];
        if (column >= 0)
        {
            model.frame.elements[static_cast<std::size_t>(column)].design = std::max(loads[node], MIN_DESIGN);
        }
    }
}

void RuinSolver::begin(const RuinModel& model, RuinBody& body, int modelIndex) const
{
    const std::vector<RuinElement>& elements = model.frame.elements;
    body.model = modelIndex;
    body.integrity.assign(elements.size(), 1.0f);
    body.state.assign(elements.size(), RUIN_STANDING);
    body.rubble.assign(elements.size(), 0.0f);
    body.held.assign(model.frame.columnOf.size(), 0);
    for (std::size_t i = 0; i < elements.size(); ++i)
    {
        if (!elements[i].present)
        {
            body.state[i] = RUIN_FALLEN;
            body.integrity[i] = 0.0f;
        }
    }
}

void RuinSolver::hit(const RuinModel& model, RuinSite& site, const godot::Vector3& at, float radius, float damage,
    std::vector<RuinRelease>& released) const
{
    RuinBody& body = site.body;
    const float dx = static_cast<float>(at.x) - site.originX;
    const float dz = static_cast<float>(at.z) - site.originZ;
    const godot::Vector3 local((dx * site.cosA - dz * site.sinA) / site.scale, at.y / site.scale,
        (dx * site.sinA + dz * site.cosA) / site.scale);
    const float reach = radius * RUIN_REACH;
    const std::vector<RuinElement>& elements = model.frame.elements;
    for (std::size_t i = 0; i < elements.size(); ++i)
    {
        const RuinElement& element = elements[i];
        if (body.state[i] == RUIN_FALLEN)
        {
            continue;
        }
        const godot::Vector3 gap = ((local - element.center).abs() - element.half).max(godot::Vector3());
        const float distance = static_cast<float>(gap.length()) * site.scale;
        if (distance >= reach)
        {
            continue;
        }
        const float share = 1.0f - RUIN_FALLOFF * distance / reach;
        const float strength = site.toughness * RUIN_TOUGHNESS[element.type];
        body.integrity[i] -= damage / strength * share * (0.7f + 0.6f * jitter(static_cast<int>(i)));
        if (body.integrity[i] <= 0.0f)
        {
            release(body, static_cast<int>(i), RELEASE_SHATTER, local, released);
        }
        body.stressed = true;
    }
}

void RuinSolver::step(
    const RuinModel& model, RuinBody& body, float delta, std::vector<RuinRelease>& released) const
{
    const std::size_t before = released.size();
    findSupport(model.frame, body, released);
    const std::vector<float> loads = carry(model.frame, body);
    const bool tired = tire(model.frame, body, loads, delta);
    body.stressed = tired || released.size() > before;
}

float RuinSolver::remaining(const RuinModel& model, const RuinBody& body, bool countWear) const
{
    float total = 0.0f;
    float left = 0.0f;
    for (std::size_t i = 0; i < model.frame.elements.size(); ++i)
    {
        const RuinElement& element = model.frame.elements[i];
        if (!element.present)
        {
            continue;
        }
        total += element.weight;
        if (body.state[i] == RUIN_FALLEN)
        {
            continue;
        }
        if (countWear)
        {
            left += element.weight * body.integrity[i];
        }
        else
        {
            left += element.weight;
        }
    }
    if (total <= 0.0f)
    {
        return 0.0f;
    }
    return left / total;
}

float RuinSolver::distanceTo(const RuinSite& site, float x, float z) const
{
    const float dx = x - site.x;
    const float dz = z - site.z;
    const float gapX = std::max(0.0f, std::abs(dx * site.cosA - dz * site.sinA) - site.halfX);
    const float gapZ = std::max(0.0f, std::abs(dx * site.sinA + dz * site.cosA) - site.halfZ);
    return std::hypot(gapX, gapZ);
}

void RuinSolver::findSupport(const RuinFrame& frame, RuinBody& body, std::vector<RuinRelease>& released) const
{
    const int perStorey = nodesPerStorey(frame);
    const int nodes = static_cast<int>(frame.columnOf.size());
    std::fill(body.held.begin(), body.held.end(), std::uint8_t{ 0 });

    // 받침은 땅에서 위로 이어진다. 끊긴 기둥의 절점은 보로 이어진 이웃 기둥이 대신 든다.
    for (int first = 0; first < nodes; first += perStorey)
    {
        for (int node = first; node < first + perStorey; ++node)
        {
            const int column = frame.columnOf[static_cast<std::size_t>(node)];
            if (!isStanding(body, column))
            {
                continue;
            }
            const bool based = first == 0 || body.held[static_cast<std::size_t>(node - perStorey)] != 0;
            if (!based || body.integrity[static_cast<std::size_t>(column)] <= 0.0f)
            {
                release(body, column, RELEASE_FALL, frame.elements[static_cast<std::size_t>(column)].center, released);
                continue;
            }
            body.held[static_cast<std::size_t>(node)] = 1;
        }
        for (int node = first; node < first + perStorey; ++node)
        {
            const std::size_t n = static_cast<std::size_t>(node);
            if (body.held[n] != 0 || frame.columnOf[n] < 0)
            {
                continue;
            }
            for (const int beam : findBridges(frame, body, node))
            {
                if (beam >= 0)
                {
                    body.held[n] = 2;
                }
            }
        }
    }

    for (std::size_t i = 0; i < frame.elements.size(); ++i)
    {
        if (body.state[i] != RUIN_FALLEN && frame.elements[i].type != RUIN_COLUMN)
        {
            checkElement(frame, body, static_cast<int>(i), released);
        }
    }
}

void RuinSolver::checkElement(
    const RuinFrame& frame, RuinBody& body, int index, std::vector<RuinRelease>& released) const
{
    const std::size_t i = static_cast<std::size_t>(index);
    const RuinElement& element = frame.elements[i];
    if (body.integrity[i] <= 0.0f)
    {
        release(body, index, RELEASE_FALL, element.center, released);
        return;
    }
    if (element.type == RUIN_WALL || element.type == RUIN_BEAM)
    {
        for (std::size_t end = 0; end < 2; ++end)
        {
            const int node = element.nodes[end];
            if (node >= 0 && body.held[static_cast<std::size_t>(node)] == 0)
            {
                release(body, index, RELEASE_FALL, element.center, released);
                return;
            }
        }
        return;
    }

    int count = 0;
    int edge = -1; // 두 끝이 모두 받쳐진 변
    for (std::size_t corner = 0; corner < 4; ++corner)
    {
        const bool here = body.held[static_cast<std::size_t>(element.nodes[corner])] != 0;
        const bool next = body.held[static_cast<std::size_t>(element.nodes[(corner + 1) % 4])] != 0;
        if (here)
        {
            ++count;
        }
        if (here && next)
        {
            edge = static_cast<int>(corner);
        }
    }
    if (count >= 3 && body.state[i] == RUIN_STANDING)
    {
        return;
    }
    if (count < 2 || edge < 0 || element.type == RUIN_ROOF)
    {
        release(body, index, RELEASE_FALL, element.center, released);
        return;
    }
    if (body.state[i] == RUIN_STANDING)
    {
        // nodes는 (낮은 x, 낮은 z)에서 시작해 +X, +Z, -X 순서로 돈다.
        constexpr std::array<int, 4> edgeX = { 0, 1, 0, -1 };
        constexpr std::array<int, 4> edgeZ = { -1, 0, 1, 0 };
        const std::size_t e = static_cast<std::size_t>(edge);
        const godot::Vector3 pivot = element.center
            + godot::Vector3(element.half.x * static_cast<float>(edgeX[e]), 0.0f,
                element.half.z * static_cast<float>(edgeZ[e]));
        release(body, index, RELEASE_HANG, pivot, released);
    }
}

std::vector<float> RuinSolver::carry(const RuinFrame& frame, const RuinBody& body) const
{
    std::vector<float> loads(frame.columnOf.size(), 0.0f);
    for (std::size_t i = 0; i < frame.elements.size(); ++i)
    {
        const RuinElement& element = frame.elements[i];
        if (body.state[i] == RUIN_FALLEN || element.type == RUIN_COLUMN)
        {
            continue;
        }
        std::size_t ends = 2;
        if (element.type == RUIN_SLAB || element.type == RUIN_ROOF)
        {
            ends = 4;
        }
        int count = 0;
        for (std::size_t end = 0; end < ends; ++end)
        {
            const int node = element.nodes[end];
            if (node >= 0 && body.held[static_cast<std::size_t>(node)] != 0)
            {
                ++count;
            }
        }
        for (std::size_t end = 0; end < ends; ++end)
        {
            const int node = element.nodes[end];
            if (node >= 0 && body.held[static_cast<std::size_t>(node)] != 0)
            {
                loads[static_cast<std::size_t>(node)]
                    += (element.weight + body.rubble[i]) / static_cast<float>(count);
            }
        }
    }

    const int perStorey = nodesPerStorey(frame);
    for (int first = static_cast<int>(loads.size()) - perStorey; first >= 0; first -= perStorey)
    {
        for (int node = first; node < first + perStorey; ++node)
        {
            if (body.held[static_cast<std::size_t>(node)] != 2)
            {
                continue;
            }
            const std::array<int, RUIN_SIDES> bridges = findBridges(frame, body, node);
            const float links = static_cast<float>(RUIN_SIDES - std::count(bridges.begin(), bridges.end(), -1));
            for (const int beam : bridges)
            {
                if (beam >= 0)
                {
                    const int other = otherEnd(frame.elements[static_cast<std::size_t>(beam)], node);
                    loads[static_cast<std::size_t>(other)] += loads[static_cast<std::size_t>(node)] / links;
                }
            }
        }
        for (int node = first; node < first + perStorey && first > 0; ++node)
        {
            const std::size_t n = static_cast<std::size_t>(node);
            if (body.held[n] == 1)
            {
                loads[n - static_cast<std::size_t>(perStorey)]
                    += loads[n] + frame.elements[static_cast<std::size_t>(frame.columnOf[n])].weight;
            }
        }
    }
    return loads;
}

bool RuinSolver::tire(
    const RuinFrame& frame, RuinBody& body, const std::vector<float>& loads, float delta) const
{
    // 기둥 곁에 서 있는 벽체가 하중을 나눠 진다.
    std::vector<float> help(loads.size(), 0.0f);
    for (std::size_t i = 0; i < frame.elements.size(); ++i)
    {
        const RuinElement& element = frame.elements[i];
        if (element.type == RUIN_WALL && body.state[i] == RUIN_STANDING)
        {
            help[static_cast<std::size_t>(element.nodes[2])] += RUIN_WALL_HELP * body.integrity[i];
            help[static_cast<std::size_t>(element.nodes[3])] += RUIN_WALL_HELP * body.integrity[i];
        }
    }

    bool tired = false;
    for (std::size_t n = 0; n < loads.size(); ++n)
    {
        if (body.held[n] == 0)
        {
            continue;
        }
        const std::size_t column = static_cast<std::size_t>(frame.columnOf[n]);
        const float design = frame.elements[column].design;
        if (body.held[n] == 1)
        {
            const float strength = design * RUIN_SAFETY * (body.integrity[column] + help[n]);
            const float ratio = std::min(MAX_OVERLOAD, loads[n] / std::max(strength, NOTHING_LEFT));
            if (ratio > RUIN_STRESS_LIMIT)
            {
                body.integrity[column] -= RUIN_FATIGUE * (ratio - RUIN_STRESS_LIMIT * 0.8f) * delta;
                tired = true;
            }
            continue;
        }
        const std::array<int, RUIN_SIDES> bridges = findBridges(frame, body, static_cast<int>(n));
        const float links = static_cast<float>(RUIN_SIDES - std::count(bridges.begin(), bridges.end(), -1));
        for (const int beam : bridges)
        {
            if (beam >= 0)
            {
                const float ratio = std::min(MAX_OVERLOAD, loads[n] / links / (design * 0.5f));
                body.integrity[static_cast<std::size_t>(beam)] -= RUIN_BRIDGE_FATIGUE * ratio * delta;
                tired = true;
            }
        }
    }
    return tired;
}

void RuinSolver::release(RuinBody& body, int element, std::uint8_t kind, const godot::Vector3& origin,
    std::vector<RuinRelease>& released) const
{
    const std::size_t i = static_cast<std::size_t>(element);
    if (kind == RELEASE_HANG)
    {
        body.state[i] = RUIN_HANGING;
    }
    else
    {
        body.state[i] = RUIN_FALLEN;
        body.integrity[i] = 0.0f;
    }
    released.push_back(RuinRelease{ element, kind, origin });
}

std::array<int, RUIN_SIDES> RuinSolver::findBridges(const RuinFrame& frame, const RuinBody& body, int node) const
{
    // 줄 끝 절점에는 다음 줄로 넘어가는 보가 없으므로 앞 번호를 그대로 읽어도 된다.
    const int row = frame.baysX + 1;
    std::array<int, RUIN_SIDES> bridges = { frame.beamX[static_cast<std::size_t>(node)], -1,
        frame.beamZ[static_cast<std::size_t>(node)], -1 };
    if (node >= 1)
    {
        bridges[1] = frame.beamX[static_cast<std::size_t>(node - 1)];
    }
    if (node >= row)
    {
        bridges[3] = frame.beamZ[static_cast<std::size_t>(node - row)];
    }
    for (int& beam : bridges)
    {
        if (!isStanding(body, beam) || body.integrity[static_cast<std::size_t>(beam)] <= 0.0f)
        {
            beam = -1;
            continue;
        }
        const int other = otherEnd(frame.elements[static_cast<std::size_t>(beam)], node);
        if (body.held[static_cast<std::size_t>(other)] != 1)
        {
            beam = -1;
        }
    }
    return bridges;
}

int RuinSolver::otherEnd(const RuinElement& beam, int node) const
{
    if (beam.nodes[0] == node)
    {
        return beam.nodes[1];
    }
    return beam.nodes[0];
}

bool RuinSolver::isStanding(const RuinBody& body, int element) const
{
    return element >= 0 && body.state[static_cast<std::size_t>(element)] == RUIN_STANDING;
}

int RuinSolver::nodesPerStorey(const RuinFrame& frame) const
{
    return (frame.baysX + 1) * (frame.baysZ + 1);
}

float RuinSolver::jitter(int element) const
{
    std::uint32_t h = static_cast<std::uint32_t>(element) * 2654435761u;
    h ^= h >> 15;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
