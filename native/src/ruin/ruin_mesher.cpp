#include "ruin_mesher.hpp"

#include <algorithm>
#include <cmath>
#include <limits>

constexpr std::size_t SOURCE_CORNER = 8;
constexpr float UPWARD = 0.55f;        // 법선이 이보다 위를 보면 지붕이나 바닥이다
constexpr float WALL_FILL = 0.3f;      // 겉면이 덩어리 자리의 이만큼은 채워야 두께를 준다
constexpr float CHIP = 0.16f;          // 콘크리트 모서리가 울퉁불퉁한 정도
constexpr float DENSITY = 1.0f;

void RuinMesher::addSkin(RuinModel& model, const std::vector<float>& corners) const
{
    const RuinFrame& frame = model.frame;
    RuinSurface surface;
    std::vector<std::vector<float>> polygons;
    const float stepX = (frame.maxX - frame.minX) / static_cast<float>(frame.baysX) * 0.5f;
    const float stepZ = (frame.maxZ - frame.minZ) / static_cast<float>(frame.baysZ) * 0.5f;
    const float stepY = frame.storeyHeight * 0.5f;
    for (std::size_t t = 0; t + SOURCE_CORNER * 3 <= corners.size(); t += SOURCE_CORNER * 3)
    {
        polygons.clear();
        polygons.emplace_back(corners.begin() + static_cast<std::ptrdiff_t>(t),
            corners.begin() + static_cast<std::ptrdiff_t>(t + SOURCE_CORNER * 3));
        for (int line = 1; line < frame.baysX * 2; ++line)
        {
            cut(polygons, 0, frame.minX + stepX * static_cast<float>(line));
        }
        for (int line = 1; line < frame.baysZ * 2; ++line)
        {
            cut(polygons, 2, frame.minZ + stepZ * static_cast<float>(line));
        }
        for (int line = 1; line <= frame.storeys * 2; ++line)
        {
            cut(polygons, 1, stepY * static_cast<float>(line));
        }
        const float* p = &corners[t];
        const godot::Vector3 a(p[0], p[1], p[2]);
        const godot::Vector3 b(p[8], p[9], p[10]);
        const godot::Vector3 c(p[16], p[17], p[18]);
        // 면의 방향은 감긴 순서 대신 저장된 법선에서 읽는다.
        godot::Vector3 normal = (b - a).cross(c - a).normalized();
        if (normal.dot(godot::Vector3(p[3], p[4], p[5])) < 0.0f)
        {
            normal = -normal;
        }
        for (const std::vector<float>& polygon : polygons)
        {
            const std::size_t count = polygon.size() / SOURCE_CORNER;
            godot::Vector3 middle;
            for (std::size_t v = 0; v < count; ++v)
            {
                const float* q = &polygon[v * SOURCE_CORNER];
                middle += godot::Vector3(q[0], q[1], q[2]) / static_cast<float>(count);
            }
            const float piece = static_cast<float>(findPiece(frame, middle, normal));
            for (std::size_t v = 1; v + 1 < count; ++v)
            {
                for (const std::size_t corner : { std::size_t{ 0 }, v, v + 1 })
                {
                    const auto first = polygon.begin() + static_cast<std::ptrdiff_t>(corner * SOURCE_CORNER);
                    surface.corners.insert(
                        surface.corners.end(), first, first + static_cast<std::ptrdiff_t>(SOURCE_CORNER));
                    surface.corners.push_back(piece);
                }
            }
        }
    }
    model.surfaces.push_back(std::move(surface));
}

void RuinMesher::cut(std::vector<std::vector<float>>& polygons, int axis, float value) const
{
    const std::size_t before = polygons.size();
    const std::size_t offset = static_cast<std::size_t>(axis);
    for (std::size_t i = 0; i < before; ++i)
    {
        // 평면에 걸치지 않는 다각형이 대부분이라 복사하기 전에 거른다.
        bool below = false;
        bool above = false;
        for (std::size_t v = offset; v < polygons[i].size(); v += SOURCE_CORNER)
        {
            below = below || polygons[i][v] < value;
            above = above || polygons[i][v] > value;
        }
        if (!below || !above)
        {
            continue;
        }
        const std::vector<float> source = polygons[i];
        const std::size_t count = source.size() / SOURCE_CORNER;
        std::vector<float> low;
        std::vector<float> high;
        for (std::size_t v = 0; v < count; ++v)
        {
            const float* here = &source[v * SOURCE_CORNER];
            const float* next = &source[(v + 1) % count * SOURCE_CORNER];
            const float a = here[offset] - value;
            const float b = next[offset] - value;
            if (a <= 0.0f)
            {
                low.insert(low.end(), here, here + SOURCE_CORNER);
            }
            if (a >= 0.0f)
            {
                high.insert(high.end(), here, here + SOURCE_CORNER);
            }
            if ((a < 0.0f && b > 0.0f) || (a > 0.0f && b < 0.0f))
            {
                const float share = a / (a - b);
                for (std::size_t f = 0; f < SOURCE_CORNER; ++f)
                {
                    const float mixed = here[f] + (next[f] - here[f]) * share;
                    low.push_back(mixed);
                    high.push_back(mixed);
                }
            }
        }
        const bool hasLow = low.size() >= SOURCE_CORNER * 3;
        const bool hasHigh = high.size() >= SOURCE_CORNER * 3;
        if (hasLow && hasHigh)
        {
            polygons[i] = std::move(low);
            polygons.push_back(std::move(high));
        }
    }
}

int RuinMesher::findPiece(const RuinFrame& frame, const godot::Vector3& point, const godot::Vector3& normal) const
{
    const float shareX = (point.x - frame.minX) / (frame.maxX - frame.minX);
    const float shareZ = (point.z - frame.minZ) / (frame.maxZ - frame.minZ);
    int bayX = std::clamp(static_cast<int>(std::floor(shareX * static_cast<float>(frame.baysX))), 0, frame.baysX - 1);
    int bayZ = std::clamp(static_cast<int>(std::floor(shareZ * static_cast<float>(frame.baysZ))), 0, frame.baysZ - 1);
    int bay = bayZ * frame.baysX + bayX;
    if (frame.bayStoreys[static_cast<std::size_t>(bay)] == 0)
    {
        bay = frame.nearestBay[static_cast<std::size_t>(bay)];
        bayX = bay % frame.baysX;
        bayZ = bay / frame.baysX;
    }
    const int storeys = frame.bayStoreys[static_cast<std::size_t>(bay)];
    const int storey = std::max(0, static_cast<int>(point.y / frame.storeyHeight));
    const float topLevel = static_cast<float>(storeys) * frame.storeyHeight;
    if (storey >= storeys || (normal.y > UPWARD && point.y > topLevel - frame.storeyHeight * 0.5f))
    {
        return pieceAt(frame, frame.roofOf[static_cast<std::size_t>(bay)], point);
    }

    // 면이 보는 쪽의 벽에 붙인다. 그쪽에 벽이 없으면 가장 가까운 벽을 쓴다.
    const float stepX = (frame.maxX - frame.minX) / static_cast<float>(frame.baysX);
    const float stepZ = (frame.maxZ - frame.minZ) / static_cast<float>(frame.baysZ);
    const std::size_t cell = static_cast<std::size_t>(storey) * frame.bayStoreys.size() + static_cast<std::size_t>(bay);
    int best = -1;
    float bestScore = std::numeric_limits<float>::max();
    for (std::size_t side = 0; side < RUIN_SIDES; ++side)
    {
        const int wall = frame.wallOf[cell * RUIN_SIDES + side];
        if (wall < 0)
        {
            continue;
        }
        const godot::Vector3& place = frame.elements[static_cast<std::size_t>(wall)].center;
        const float outwardX = static_cast<float>(RUIN_SIDE_X[side]);
        const float outwardZ = static_cast<float>(RUIN_SIDE_Z[side]);
        const float gap = std::abs((point.x - place.x) * outwardX + (point.z - place.z) * outwardZ);
        const float facing = normal.x * outwardX + normal.z * outwardZ;
        const float score = gap - facing * std::max(stepX, stepZ);
        if (score < bestScore)
        {
            bestScore = score;
            best = wall;
        }
    }
    if (best < 0)
    {
        best = frame.roofOf[static_cast<std::size_t>(bay)];
    }
    return pieceAt(frame, best, point);
}

int RuinMesher::pieceAt(const RuinFrame& frame, int element, const godot::Vector3& point) const
{
    const RuinElement& owner = frame.elements[static_cast<std::size_t>(element)];
    const int highX = static_cast<int>(point.x > owner.center.x);
    const int highY = static_cast<int>(point.y > owner.center.y);
    const int highZ = static_cast<int>(point.z > owner.center.z);
    if (owner.type == RUIN_ROOF)
    {
        return owner.firstPiece + highZ * 2 + highX;
    }
    if (RUIN_SIDE_X[static_cast<std::size_t>(owner.side)] != 0)
    {
        return owner.firstPiece + highZ * 2 + highY;
    }
    return owner.firstPiece + highY * 2 + highX;
}

void RuinMesher::finish(RuinModel& model) const
{
    RuinFrame& frame = model.frame;
    const std::size_t count = frame.pieces.size();
    const float big = std::numeric_limits<float>::max();
    std::vector<godot::Vector3> low(count, godot::Vector3(big, big, big));
    std::vector<godot::Vector3> high(count, godot::Vector3(-big, -big, -big));
    std::vector<godot::Vector3> spot(count);
    std::vector<float> area(count, 0.0f);
    for (const RuinSurface& surface : model.surfaces)
    {
        for (std::size_t t = 0; t + RUIN_CORNER * 3 <= surface.corners.size(); t += RUIN_CORNER * 3)
        {
            const float* p = &surface.corners[t];
            const std::size_t piece = static_cast<std::size_t>(p[8] + 0.5f);
            const godot::Vector3 a(p[0], p[1], p[2]);
            const godot::Vector3 b(p[9], p[10], p[11]);
            const godot::Vector3 c(p[18], p[19], p[20]);
            const float size = (b - a).cross(c - a).length() * 0.5f;
            for (const godot::Vector3& point : { a, b, c })
            {
                low[piece] = low[piece].min(point);
                high[piece] = high[piece].max(point);
            }
            spot[piece] += (a + b + c) / 3.0f * size;
            area[piece] += size;
        }
    }

    RuinSurface concrete;
    for (std::size_t i = 0; i < count; ++i)
    {
        RuinPiece& piece = frame.pieces[i];
        RuinElement& owner = frame.elements[static_cast<std::size_t>(piece.element)];
        if (owner.type == RUIN_ROOF)
        {
            if (area[i] > 0.0f)
            {
                piece.center = (low[i] + high[i]) * 0.5f;
                piece.half = (high[i] - low[i]) * 0.5f;
                owner.weight += area[i] * 0.12f * DENSITY;
            }
            continue;
        }
        if (owner.type != RUIN_WALL)
        {
            addBox(concrete, piece.center, piece.half, static_cast<int>(i));
            owner.weight += piece.half.x * piece.half.y * piece.half.z * 8.0f * DENSITY;
            continue;
        }

        const std::size_t side = static_cast<std::size_t>(owner.side);
        const bool facesX = RUIN_SIDE_X[side] != 0;
        float width = piece.half.x * 2.0f;
        if (facesX)
        {
            width = piece.half.z * 2.0f;
        }
        const float share = area[i] / (width * piece.half.y * 2.0f);
        if (area[i] <= 0.0f)
        {
            continue;
        }
        owner.present = true;
        const godot::Vector3 plane = spot[i] / area[i];
        godot::Vector3 bottom = low[i].max(piece.center - piece.half);
        godot::Vector3 top = high[i].min(piece.center + piece.half);
        if (share < 0.8f)
        {
            top.y = bottom.y + (top.y - bottom.y) * std::max(share, 0.2f); // 박공처럼 빈 데가 있으면 낮춘다
        }
        godot::Vector3 center = (bottom + top) * 0.5f;
        godot::Vector3 half = (top - bottom) * 0.5f;
        if (facesX)
        {
            center.x = plane.x - static_cast<float>(RUIN_SIDE_X[side]) * (RUIN_WALL_THICKNESS * 0.5f + 0.05f);
            half.x = RUIN_WALL_THICKNESS * 0.5f;
        }
        else
        {
            center.z = plane.z - static_cast<float>(RUIN_SIDE_Z[side]) * (RUIN_WALL_THICKNESS * 0.5f + 0.05f);
            half.z = RUIN_WALL_THICKNESS * 0.5f;
        }
        piece.center = center;
        piece.half = half.max(godot::Vector3(0.05f, 0.05f, 0.05f));
        if (share > WALL_FILL)
        {
            addBox(concrete, piece.center, piece.half, static_cast<int>(i));
        }
        owner.weight += piece.half.x * piece.half.y * piece.half.z * 8.0f * DENSITY;
    }
    model.surfaces.push_back(std::move(concrete));
}

void RuinMesher::addBox(RuinSurface& surface, const godot::Vector3& center, const godot::Vector3& half, int piece) const
{
    // 꼭짓점을 조금씩 안으로 밀어 깨진 콘크리트 덩어리처럼 보이게 한다. 얇은 쪽은 덜 민다.
    std::array<godot::Vector3, 8> points;
    for (int corner = 0; corner < 8; ++corner)
    {
        godot::Vector3 point = center;
        for (int axis = 0; axis < 3; ++axis)
        {
            const float sign = static_cast<float>((corner >> axis) & 1) * 2.0f - 1.0f;
            const float chip = std::min(CHIP, static_cast<float>(half[axis]) * 0.22f)
                * jitter(piece * 31 + corner * 7 + axis);
            point[axis] += sign * (half[axis] - chip);
        }
        points[static_cast<std::size_t>(corner)] = point;
    }
    // 면마다 바깥에서 볼 때 시계 방향(Godot의 앞면)
    constexpr std::array<std::array<int, 4>, 6> faces = { { { 1, 3, 7, 5 }, { 0, 4, 6, 2 }, { 2, 6, 7, 3 },
        { 0, 1, 5, 4 }, { 4, 5, 7, 6 }, { 0, 2, 3, 1 } } };
    for (const std::array<int, 4>& face : faces)
    {
        const godot::Vector3& a = points[static_cast<std::size_t>(face[0])];
        const godot::Vector3& b = points[static_cast<std::size_t>(face[1])];
        const godot::Vector3& c = points[static_cast<std::size_t>(face[2])];
        godot::Vector3 normal = (b - a).cross(c - a).normalized();
        const bool inward = normal.dot((a + c) * 0.5f - center) < 0.0f;
        if (inward)
        {
            normal = -normal;
        }
        std::array<int, 6> order = { 0, 2, 1, 0, 3, 2 };
        if (inward)
        {
            order = { 0, 1, 2, 0, 2, 3 };
        }
        for (const int index : order)
        {
            const godot::Vector3& p = points[static_cast<std::size_t>(face[static_cast<std::size_t>(index)])];
            surface.corners.insert(surface.corners.end(),
                { p.x, p.y, p.z, normal.x, normal.y, normal.z, p.x + p.z, p.y, static_cast<float>(piece) });
        }
    }
}

float RuinMesher::jitter(int seed) const
{
    std::uint32_t h = static_cast<std::uint32_t>(seed) * 2654435761u;
    h ^= h >> 15;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
