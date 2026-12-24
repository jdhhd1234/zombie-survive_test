#include "ruin_framer.hpp"

#include <algorithm>
#include <cmath>

constexpr int WALL_BINS = 48;
constexpr float WALL_SHARE = 0.16f; // 한 방향 벽 넓이의 이만큼은 모여 있어야 바깥벽으로 본다
constexpr int SAMPLES = 3;
constexpr float ROOF_GAP = 0.12f;

RuinFrame RuinFramer::plan(const std::vector<godot::Vector3>& points) const
{
    RuinFrame frame;
    float height = 0.0f;
    for (const godot::Vector3& point : points)
    {
        height = std::max(height, static_cast<float>(point.y));
    }
    frame.minX = findWall(points, height, 0, -1.0f);
    frame.maxX = findWall(points, height, 0, 1.0f);
    frame.minZ = findWall(points, height, 2, -1.0f);
    frame.maxZ = findWall(points, height, 2, 1.0f);
    int most = RUIN_MAX_BAYS;
    if (height > RUIN_TALL)
    {
        most = RUIN_TALL_BAYS;
    }
    frame.baysX = std::clamp(static_cast<int>(std::lround((frame.maxX - frame.minX) / RUIN_BAY)), 1, most);
    frame.baysZ = std::clamp(static_cast<int>(std::lround((frame.maxZ - frame.minZ) / RUIN_BAY)), 1, most);
    measureBays(frame, points);

    const std::size_t nodes = static_cast<std::size_t>((frame.baysX + 1) * (frame.baysZ + 1) * frame.storeys);
    const std::size_t cells = static_cast<std::size_t>(frame.baysX * frame.baysZ * frame.storeys);
    frame.columnOf.assign(nodes, -1);
    frame.beamX.assign(nodes, -1);
    frame.beamZ.assign(nodes, -1);
    frame.slabOf.assign(cells, -1);
    frame.wallOf.assign(cells * RUIN_SIDES, -1);
    frame.roofOf.assign(static_cast<std::size_t>(frame.baysX * frame.baysZ), -1);
    addColumns(frame, points);
    addBeams(frame, points);
    addPlates(frame);
    return frame;
}

float RuinFramer::findWall(const std::vector<godot::Vector3>& points, float height, int axis, float sign) const
{
    const float low = 0.2f;
    const float high = std::min(3.0f, height * 0.6f);
    float edge = 0.1f;
    for (const godot::Vector3& point : points)
    {
        edge = std::max(edge, static_cast<float>(point[axis]) * sign);
    }
    std::array<float, WALL_BINS> bins{};
    float total = 0.0f;
    for (std::size_t t = 0; t + 2 < points.size(); t += 3)
    {
        const godot::Vector3 cross = (points[t + 1] - points[t]).cross(points[t + 2] - points[t]);
        const float area = cross.length() * 0.5f;
        const float bottom = std::min({ points[t].y, points[t + 1].y, points[t + 2].y });
        const float top = std::max({ points[t].y, points[t + 1].y, points[t + 2].y });
        if (area < 0.0001f || std::abs(cross[axis]) < area * 2.0f * 0.7f || top < low || bottom > high)
        {
            continue;
        }
        const float place = (points[t][axis] + points[t + 1][axis] + points[t + 2][axis]) / 3.0f * sign;
        if (place <= 0.0f)
        {
            continue;
        }
        const int bin = std::min(WALL_BINS - 1, static_cast<int>(place / edge * WALL_BINS));
        bins[static_cast<std::size_t>(bin)] += area;
        total += area;
    }
    float gathered = 0.0f;
    for (int bin = WALL_BINS - 1; bin >= 0; --bin)
    {
        gathered += bins[static_cast<std::size_t>(bin)];
        if (total > 0.0f && gathered > total * WALL_SHARE)
        {
            return (static_cast<float>(bin) + 0.5f) / WALL_BINS * edge * sign;
        }
    }
    return edge * sign;
}

float RuinFramer::roofAt(const std::vector<godot::Vector3>& points, float x, float z) const
{
    float best = 0.0f;
    for (std::size_t t = 0; t + 2 < points.size(); t += 3)
    {
        const godot::Vector3& a = points[t];
        const godot::Vector3& b = points[t + 1];
        const godot::Vector3& c = points[t + 2];
        const float area = (b.x - a.x) * (c.z - a.z) - (c.x - a.x) * (b.z - a.z);
        if (std::abs(area) < 0.0001f)
        {
            continue;
        }
        const float u = ((x - a.x) * (c.z - a.z) - (c.x - a.x) * (z - a.z)) / area;
        const float v = ((b.x - a.x) * (z - a.z) - (x - a.x) * (b.z - a.z)) / area;
        if (u >= 0.0f && v >= 0.0f && u + v <= 1.0f)
        {
            best = std::max(best, static_cast<float>(a.y + (b.y - a.y) * u + (c.y - a.y) * v));
        }
    }
    return best;
}

void RuinFramer::measureBays(RuinFrame& frame, const std::vector<godot::Vector3>& points) const
{
    const std::size_t bays = static_cast<std::size_t>(frame.baysX * frame.baysZ);
    std::vector<float> lowest(bays, 0.0f);
    std::vector<float> usual(bays, 0.0f);
    const float stepX = (frame.maxX - frame.minX) / static_cast<float>(frame.baysX);
    const float stepZ = (frame.maxZ - frame.minZ) / static_cast<float>(frame.baysZ);
    float top = 0.0f;
    for (std::size_t bay = 0; bay < bays; ++bay)
    {
        const float x = frame.minX + stepX * static_cast<float>(static_cast<int>(bay) % frame.baysX);
        const float z = frame.minZ + stepZ * static_cast<float>(static_cast<int>(bay) / frame.baysX);
        std::vector<float> heights;
        for (int s = 0; s < SAMPLES * SAMPLES; ++s)
        {
            const float shareX = 0.12f + 0.38f * static_cast<float>(s % SAMPLES);
            const float shareZ = 0.12f + 0.38f * static_cast<float>(s / SAMPLES);
            heights.push_back(roofAt(points, x + stepX * shareX, z + stepZ * shareZ));
        }
        std::sort(heights.begin(), heights.end());
        lowest[bay] = heights.front();
        usual[bay] = heights[heights.size() / 2];
        top = std::max(top, lowest[bay]);
    }
    if (top < 2.0f)
    {
        top = std::max(2.5f, *std::max_element(usual.begin(), usual.end()));
    }
    frame.storeys = std::max(1, static_cast<int>(std::lround(top / RUIN_STOREY)));
    frame.storeyHeight = (top - 0.05f) / static_cast<float>(frame.storeys);
    frame.bayStoreys.assign(bays, 0);
    for (std::size_t bay = 0; bay < bays; ++bay)
    {
        const int full = static_cast<int>((lowest[bay] + 0.2f) / frame.storeyHeight);
        frame.bayStoreys[bay] = std::clamp(full, 0, frame.storeys);
        if (full == 0 && usual[bay] > 2.0f)
        {
            frame.bayStoreys[bay] = 1;
        }
    }
    if (*std::max_element(frame.bayStoreys.begin(), frame.bayStoreys.end()) == 0)
    {
        std::fill(frame.bayStoreys.begin(), frame.bayStoreys.end(), 1);
    }
    frame.nearestBay.assign(bays, 0);
    for (std::size_t bay = 0; bay < bays; ++bay)
    {
        int best = 1 << 20;
        for (std::size_t other = 0; other < bays; ++other)
        {
            const int dx = static_cast<int>(bay) % frame.baysX - static_cast<int>(other) % frame.baysX;
            const int dz = static_cast<int>(bay) / frame.baysX - static_cast<int>(other) / frame.baysX;
            if (frame.bayStoreys[other] > 0 && dx * dx + dz * dz < best)
            {
                best = dx * dx + dz * dz;
                frame.nearestBay[bay] = static_cast<int>(other);
            }
        }
    }
}

void RuinFramer::addColumns(RuinFrame& frame, const std::vector<godot::Vector3>& points) const
{
    const std::size_t perStorey = static_cast<std::size_t>((frame.baysX + 1) * (frame.baysZ + 1));
    std::vector<float> roofs(perStorey, 0.0f);
    for (int z = 0; z <= frame.baysZ; ++z)
    {
        for (int x = 0; x <= frame.baysX; ++x)
        {
            const godot::Vector3 place = nodePlace(frame, x, z);
            roofs[static_cast<std::size_t>(z * (frame.baysX + 1) + x)] = roofAt(points, place.x, place.z);
        }
    }
    for (int k = 0; k < frame.storeys; ++k)
    {
        for (int z = 0; z <= frame.baysZ; ++z)
        {
            for (int x = 0; x <= frame.baysX; ++x)
            {
                const int around = std::max({ storeysAt(frame, x - 1, z - 1), storeysAt(frame, x, z - 1),
                    storeysAt(frame, x - 1, z), storeysAt(frame, x, z) });
                if (around <= k)
                {
                    continue;
                }
                const float base = static_cast<float>(k) * frame.storeyHeight;
                float top = base + frame.storeyHeight;
                const float roof = roofs[static_cast<std::size_t>(z * (frame.baysX + 1) + x)] - ROOF_GAP;
                if (roof < top)
                {
                    top = std::max(roof, base + frame.storeyHeight * 0.6f);
                }
                RuinElement column;
                column.type = RUIN_COLUMN;
                column.bayX = std::min(x, frame.baysX - 1);
                column.bayZ = std::min(z, frame.baysZ - 1);
                column.storey = k;
                column.center = nodePlace(frame, x, z);
                column.center.y = (base + top) * 0.5f;
                column.half = godot::Vector3(RUIN_COLUMN_SIZE, top - base, RUIN_COLUMN_SIZE) * 0.5f;
                const int node = nodeAt(frame, x, z, k);
                column.nodes[0] = node;
                frame.columnOf[static_cast<std::size_t>(node)] = static_cast<int>(frame.elements.size());
                frame.elements.push_back(column);
                addPieces(frame, static_cast<int>(frame.elements.size()) - 1, 1, 2, 1);
            }
        }
    }
}

void RuinFramer::addBeams(RuinFrame& frame, const std::vector<godot::Vector3>& points) const
{
    for (int k = 0; k < frame.storeys; ++k)
    {
        for (int z = 0; z <= frame.baysZ; ++z)
        {
            for (int x = 0; x <= frame.baysX; ++x)
            {
                for (int along = 0; along < 2; ++along)
                {
                    const int nextX = x + 1 - along;
                    const int nextZ = z + along;
                    if (nextX > frame.baysX || nextZ > frame.baysZ)
                    {
                        continue;
                    }
                    const int from = nodeAt(frame, x, z, k);
                    const int to = nodeAt(frame, nextX, nextZ, k);
                    int beside = std::max(storeysAt(frame, x, z), storeysAt(frame, x, z - 1));
                    if (along == 1)
                    {
                        beside = std::max(storeysAt(frame, x, z), storeysAt(frame, x - 1, z));
                    }
                    if (beside <= k || frame.columnOf[static_cast<std::size_t>(from)] < 0
                        || frame.columnOf[static_cast<std::size_t>(to)] < 0)
                    {
                        continue;
                    }
                    const godot::Vector3 a = nodePlace(frame, x, z);
                    const godot::Vector3 b = nodePlace(frame, nextX, nextZ);
                    const godot::Vector3 middle = (a + b) * 0.5f;
                    const float level = static_cast<float>(k + 1) * frame.storeyHeight - RUIN_SLAB_THICKNESS;
                    const float roof = roofAt(points, middle.x, middle.z) - ROOF_GAP;
                    RuinElement beam;
                    beam.type = RUIN_BEAM;
                    beam.bayX = std::min(x, frame.baysX - 1);
                    beam.bayZ = std::min(z, frame.baysZ - 1);
                    beam.storey = k;
                    beam.center = middle;
                    beam.center.y = std::max(std::min(level, roof), level - frame.storeyHeight * 0.4f)
                        - RUIN_BEAM_DEPTH * 0.5f;
                    const float length = a.distance_to(b) - RUIN_COLUMN_SIZE;
                    beam.half = godot::Vector3(length, RUIN_BEAM_DEPTH, RUIN_BEAM_WIDTH) * 0.5f;
                    if (along == 1)
                    {
                        beam.half = godot::Vector3(RUIN_BEAM_WIDTH, RUIN_BEAM_DEPTH, length) * 0.5f;
                    }
                    beam.nodes[0] = from;
                    beam.nodes[1] = to;
                    const int index = static_cast<int>(frame.elements.size());
                    frame.elements.push_back(beam);
                    if (along == 0)
                    {
                        frame.beamX[static_cast<std::size_t>(from)] = index;
                        addPieces(frame, index, 2, 1, 1);
                    }
                    else
                    {
                        frame.beamZ[static_cast<std::size_t>(from)] = index;
                        addPieces(frame, index, 1, 1, 2);
                    }
                }
            }
        }
    }
}

void RuinFramer::addPlates(RuinFrame& frame) const
{
    for (int z = 0; z < frame.baysZ; ++z)
    {
        for (int x = 0; x < frame.baysX; ++x)
        {
            const int storeys = storeysAt(frame, x, z);
            const std::size_t bay = static_cast<std::size_t>(z * frame.baysX + x);
            const godot::Vector3 a = nodePlace(frame, x, z);
            const godot::Vector3 b = nodePlace(frame, x + 1, z + 1);
            for (int k = 0; k < storeys; ++k)
            {
                RuinElement slab;
                slab.type = RUIN_SLAB;
                slab.bayX = x;
                slab.bayZ = z;
                slab.storey = k;
                slab.center = (a + b) * 0.5f;
                slab.center.y = static_cast<float>(k + 1) * frame.storeyHeight - RUIN_SLAB_THICKNESS * 0.5f - 0.04f;
                slab.half = godot::Vector3((b.x - a.x) * 0.5f, RUIN_SLAB_THICKNESS * 0.5f, (b.z - a.z) * 0.5f);
                slab.nodes = { nodeAt(frame, x, z, k), nodeAt(frame, x + 1, z, k), nodeAt(frame, x + 1, z + 1, k),
                    nodeAt(frame, x, z + 1, k) };
                const int index = static_cast<int>(frame.elements.size());
                frame.slabOf[static_cast<std::size_t>(k) * frame.bayStoreys.size() + bay] = index;
                frame.elements.push_back(slab);
                addPieces(frame, index, 2, 1, 2);
                for (int side = 0; side < RUIN_SIDES; ++side)
                {
                    const std::size_t s = static_cast<std::size_t>(side);
                    if (storeysAt(frame, x + RUIN_SIDE_X[s], z + RUIN_SIDE_Z[s]) <= k)
                    {
                        addWall(frame, x, z, k, side);
                    }
                }
            }
            if (storeys > 0)
            {
                RuinElement roof;
                roof.type = RUIN_ROOF;
                roof.bayX = x;
                roof.bayZ = z;
                roof.storey = storeys - 1;
                roof.center = (a + b) * 0.5f;
                roof.center.y = static_cast<float>(storeys) * frame.storeyHeight;
                roof.half = godot::Vector3((b.x - a.x) * 0.5f, 0.1f, (b.z - a.z) * 0.5f);
                roof.nodes = { nodeAt(frame, x, z, storeys - 1), nodeAt(frame, x + 1, z, storeys - 1),
                    nodeAt(frame, x + 1, z + 1, storeys - 1), nodeAt(frame, x, z + 1, storeys - 1) };
                frame.roofOf[bay] = static_cast<int>(frame.elements.size());
                frame.elements.push_back(roof);
                addPieces(frame, frame.roofOf[bay], 2, 1, 2);
            }
        }
    }
}

void RuinFramer::addWall(RuinFrame& frame, int bayX, int bayZ, int storey, int side) const
{
    const std::size_t s = static_cast<std::size_t>(side);
    const float stepX = (frame.maxX - frame.minX) / static_cast<float>(frame.baysX);
    const float stepZ = (frame.maxZ - frame.minZ) / static_cast<float>(frame.baysZ);
    RuinElement wall;
    wall.type = RUIN_WALL;
    wall.bayX = bayX;
    wall.bayZ = bayZ;
    wall.storey = storey;
    wall.side = side;
    wall.center.x = frame.minX + stepX * (static_cast<float>(bayX) + 0.5f + 0.5f * RUIN_SIDE_X[s]);
    wall.center.z = frame.minZ + stepZ * (static_cast<float>(bayZ) + 0.5f + 0.5f * RUIN_SIDE_Z[s]);
    wall.center.y = (static_cast<float>(storey) + 0.5f) * frame.storeyHeight;
    const bool facesX = RUIN_SIDE_X[s] != 0;
    int firstX = bayX;
    int firstZ = bayZ;
    int secondX = bayX;
    int secondZ = bayZ;
    if (facesX)
    {
        wall.half = godot::Vector3(RUIN_WALL_THICKNESS, frame.storeyHeight, stepZ) * 0.5f;
        firstX += (RUIN_SIDE_X[s] + 1) / 2;
        secondX = firstX;
        ++secondZ;
    }
    else
    {
        wall.half = godot::Vector3(stepX, frame.storeyHeight, RUIN_WALL_THICKNESS) * 0.5f;
        firstZ += (RUIN_SIDE_Z[s] + 1) / 2;
        secondZ = firstZ;
        ++secondX;
    }
    if (storey > 0)
    {
        wall.nodes[0] = nodeAt(frame, firstX, firstZ, storey - 1);
        wall.nodes[1] = nodeAt(frame, secondX, secondZ, storey - 1);
    }
    // 양끝 기둥. 벽이 서 있는 동안 기둥의 하중을 덜어 준다.
    wall.nodes[2] = nodeAt(frame, firstX, firstZ, storey);
    wall.nodes[3] = nodeAt(frame, secondX, secondZ, storey);
    wall.present = false; // RuinMesher가 원본의 외벽을 찾으면 세운다
    const int index = static_cast<int>(frame.elements.size());
    const std::size_t cell = static_cast<std::size_t>(storey) * frame.bayStoreys.size()
        + static_cast<std::size_t>(bayZ * frame.baysX + bayX);
    frame.wallOf[cell * RUIN_SIDES + s] = index;
    frame.elements.push_back(wall);
    if (facesX)
    {
        addPieces(frame, index, 1, 2, 2);
    }
    else
    {
        addPieces(frame, index, 2, 2, 1);
    }
}

void RuinFramer::addPieces(RuinFrame& frame, int element, int countX, int countY, int countZ) const
{
    RuinElement& owner = frame.elements[static_cast<std::size_t>(element)];
    owner.firstPiece = static_cast<int>(frame.pieces.size());
    owner.pieceCount = countX * countY * countZ;
    const godot::Vector3 half(owner.half.x / static_cast<float>(countX), owner.half.y / static_cast<float>(countY),
        owner.half.z / static_cast<float>(countZ));
    // 순서는 z, y, x다. RuinMesher가 같은 순서로 덩어리를 찾는다.
    for (int z = 0; z < countZ; ++z)
    {
        for (int y = 0; y < countY; ++y)
        {
            for (int x = 0; x < countX; ++x)
            {
                RuinPiece piece;
                piece.element = element;
                piece.half = half;
                piece.center = owner.center - owner.half
                    + godot::Vector3(half.x * static_cast<float>(2 * x + 1), half.y * static_cast<float>(2 * y + 1),
                        half.z * static_cast<float>(2 * z + 1));
                frame.pieces.push_back(piece);
            }
        }
    }
}

int RuinFramer::storeysAt(const RuinFrame& frame, int bayX, int bayZ) const
{
    if (bayX < 0 || bayZ < 0 || bayX >= frame.baysX || bayZ >= frame.baysZ)
    {
        return 0;
    }
    return frame.bayStoreys[static_cast<std::size_t>(bayZ * frame.baysX + bayX)];
}

int RuinFramer::nodeAt(const RuinFrame& frame, int x, int z, int storey) const
{
    return (storey * (frame.baysZ + 1) + z) * (frame.baysX + 1) + x;
}

godot::Vector3 RuinFramer::nodePlace(const RuinFrame& frame, int x, int z) const
{
    // 바깥 줄 기둥은 외벽 안쪽에 선다.
    const float lowX = frame.minX + RUIN_INSET;
    const float lowZ = frame.minZ + RUIN_INSET;
    const float spanX = frame.maxX - frame.minX - RUIN_INSET * 2.0f;
    const float spanZ = frame.maxZ - frame.minZ - RUIN_INSET * 2.0f;
    return godot::Vector3(lowX + spanX * static_cast<float>(x) / static_cast<float>(frame.baysX), 0.0f,
        lowZ + spanZ * static_cast<float>(z) / static_cast<float>(frame.baysZ));
}
