#include "ruin_debris.hpp"

#include <algorithm>
#include <cmath>

constexpr float DEBRIS_STEP = 0.05f;
constexpr float LAND_GAP = 0.15f;     // 슬래브 윗면보다 이만큼 낮아도 그 위에 떨어진 것으로 본다
constexpr float ROLL_HEIGHT = 0.7f;   // 이웃 칸이 이보다 낮으면 굴러 내린다
constexpr int ROLL_STEPS = 4;
constexpr float HANG_ANGLE = 0.85f;
constexpr float HANG_TIME = 0.7f;
constexpr float WALL_PUSH = 1.3f;     // 벽이 바깥으로 넘어가는 빠르기
constexpr float SHATTER_SPEED = 5.0f;
constexpr float LOUD_SPEED = 3.0f;    // 이보다 빨리 부딪히면 먼지가 인다
constexpr float HALF_TURN = 1.5708f;

void RuinDebris::begin(const RuinModel& model, RuinBody& body) const
{
    const RuinFrame& frame = model.frame;
    body.chunks.assign(frame.pieces.size(), RuinChunk());
    for (std::size_t i = 0; i < frame.pieces.size(); ++i)
    {
        body.chunks[i].position = frame.pieces[i].center;
    }
    body.pileWidth
        = static_cast<int>(std::ceil((frame.maxX - frame.minX + RUIN_PILE_MARGIN * 2.0f) / RUIN_PILE_CELL));
    body.pileDepth
        = static_cast<int>(std::ceil((frame.maxZ - frame.minZ + RUIN_PILE_MARGIN * 2.0f) / RUIN_PILE_CELL));
    body.pile.assign(static_cast<std::size_t>(body.pileWidth * body.pileDepth), 0.0f);
}

void RuinDebris::release(
    const RuinModel& model, RuinBody& body, const std::vector<RuinRelease>& released) const
{
    for (const RuinRelease& cause : released)
    {
        const RuinElement& element = model.frame.elements[static_cast<std::size_t>(cause.element)];
        if (element.type == RUIN_SLAB)
        {
            spill(body, cause.element);
        }
        if (cause.kind == RELEASE_HANG)
        {
            hang(model, body, cause);
        }
        else
        {
            for (int piece = element.firstPiece; piece < element.firstPiece + element.pieceCount; ++piece)
            {
                drop(model, body, piece, cause);
            }
        }
        if (element.storey == 0 && (element.type == RUIN_WALL || element.type == RUIN_COLUMN))
        {
            body.groundChanged = true;
        }
        body.moving = true;
    }
}

void RuinDebris::drop(const RuinModel& model, RuinBody& body, int piece, const RuinRelease& cause) const
{
    const RuinElement& element = model.frame.elements[static_cast<std::size_t>(cause.element)];
    RuinChunk& chunk = body.chunks[static_cast<std::size_t>(piece)];
    chunk.state = CHUNK_FALLING;
    chunk.restOn = -1;
    chunk.velocity = godot::Vector3();
    chunk.spin = godot::Vector3();
    if (cause.kind == RELEASE_SHATTER)
    {
        godot::Vector3 away = chunk.position - cause.origin;
        away.y = std::abs(away.y) * 0.5f + 0.4f;
        chunk.velocity = away.normalized() * SHATTER_SPEED * (0.4f + 0.6f * jitter(piece));
        chunk.spin = godot::Vector3(jitter(piece + 1) - 0.5f, jitter(piece + 2) - 0.5f, jitter(piece + 3) - 0.5f) * 7.0f;
    }
    else if (element.type == RUIN_WALL)
    {
        // 벽은 바깥으로 넘어진다. 위쪽 덩어리일수록 멀리 간다.
        const std::size_t side = static_cast<std::size_t>(element.side);
        const float push = WALL_PUSH * (0.5f + jitter(piece));
        const godot::Vector3 outward(
            static_cast<float>(RUIN_SIDE_X[side]), 0.0f, static_cast<float>(RUIN_SIDE_Z[side]));
        chunk.velocity = outward * push;
        chunk.spin = godot::Vector3(0.0f, 1.0f, 0.0f).cross(outward) * push * 0.6f;
    }
}

void RuinDebris::hang(const RuinModel& model, RuinBody& body, const RuinRelease& cause) const
{
    const RuinElement& slab = model.frame.elements[static_cast<std::size_t>(cause.element)];
    const godot::Vector3 arm = slab.center - cause.origin;
    const float reach = static_cast<float>(arm.length()) * 2.0f;
    // 떨어진 쪽 끝이 아래층 바닥에 닿을 때까지 기운다.
    const float dropShare = std::min(1.0f, model.frame.storeyHeight * 0.95f / std::max(reach, 0.1f));
    const float angle = std::min(HANG_ANGLE, std::asin(dropShare));
    const godot::Vector3 axis = arm.normalized().cross(godot::Vector3(0.0f, -1.0f, 0.0f)).normalized();
    const godot::Quaternion turn(axis, angle);
    for (int piece = slab.firstPiece; piece < slab.firstPiece + slab.pieceCount; ++piece)
    {
        RuinChunk& chunk = body.chunks[static_cast<std::size_t>(piece)];
        chunk.state = CHUNK_SETTLING;
        chunk.timer = 0.0f;
        chunk.span = HANG_TIME;
        chunk.fromPosition = chunk.position;
        chunk.fromTurn = chunk.turn;
        chunk.goalPosition = cause.origin + turn.xform(chunk.position - cause.origin);
        chunk.goalTurn = turn;
    }
}

void RuinDebris::spill(RuinBody& body, int slab) const
{
    body.rubble[static_cast<std::size_t>(slab)] = 0.0f;
    for (RuinChunk& chunk : body.chunks)
    {
        if (chunk.restOn == slab)
        {
            chunk.restOn = -1;
            chunk.state = CHUNK_FALLING;
            chunk.velocity = godot::Vector3();
            chunk.spin = godot::Vector3();
        }
    }
}

void RuinDebris::step(
    const RuinModel& model, RuinBody& body, float delta, std::vector<RuinImpact>& impacts) const
{
    const int steps = std::max(1, static_cast<int>(std::ceil(delta / DEBRIS_STEP)));
    const float slice = delta / static_cast<float>(steps);
    for (int s = 0; s < steps && body.moving; ++s)
    {
        body.moving = false;
        for (std::size_t i = 0; i < body.chunks.size(); ++i)
        {
            RuinChunk& chunk = body.chunks[i];
            if (chunk.state == CHUNK_FALLING)
            {
                fall(model, body, static_cast<int>(i), slice, impacts);
                body.moving = true;
            }
            else if (chunk.state == CHUNK_SETTLING)
            {
                settle(chunk, slice);
                body.moving = true;
            }
        }
    }
}

void RuinDebris::fall(
    const RuinModel& model, RuinBody& body, int piece, float delta, std::vector<RuinImpact>& impacts) const
{
    const RuinFrame& frame = model.frame;
    const RuinPiece& shape = frame.pieces[static_cast<std::size_t>(piece)];
    RuinChunk& chunk = body.chunks[static_cast<std::size_t>(piece)];
    const float thin = std::min({ shape.half.x, shape.half.y, shape.half.z });
    float extent = shape.half.y;
    if (chunk.spin.length_squared() > 0.0f || chunk.turn.get_angle() > 0.01f)
    {
        extent = thin;
    }
    const int slab = findFloor(frame, body, chunk.position, chunk.position.y - extent);
    chunk.velocity.y -= RUIN_GRAVITY * delta;
    chunk.position += chunk.velocity * delta;
    const float turning = static_cast<float>(chunk.spin.length());
    if (turning > 0.0f)
    {
        chunk.turn = (godot::Quaternion(chunk.spin / turning, turning * delta) * chunk.turn).normalized();
    }

    int cell = -1;
    float level = 0.0f;
    if (slab >= 0)
    {
        level = floorTop(frame, body, slab);
    }
    else
    {
        cell = pileCell(frame, body, chunk.position.x, chunk.position.z);
        level = body.pile[static_cast<std::size_t>(cell)];
    }
    if (chunk.position.y - extent > level)
    {
        return;
    }

    const float weight = pieceWeight(model, piece);
    const float speed = -static_cast<float>(chunk.velocity.y);
    if (speed > LOUD_SPEED && weight > 0.0f)
    {
        impacts.push_back(RuinImpact{ chunk.position, weight, speed, slab });
    }
    chunk.goalPosition = chunk.position;
    if (slab >= 0)
    {
        chunk.restOn = slab;
        body.rubble[static_cast<std::size_t>(slab)] += weight;
        body.integrity[static_cast<std::size_t>(slab)] -= RUIN_IMPACT * weight * speed;
        body.stressed = true;
    }
    else
    {
        const int low = rollDown(body, cell);
        if (low != cell)
        {
            const int stepX = low % body.pileWidth - cell % body.pileWidth;
            const int stepZ = low / body.pileWidth - cell / body.pileWidth;
            chunk.goalPosition.x += static_cast<float>(stepX) * RUIN_PILE_CELL;
            chunk.goalPosition.z += static_cast<float>(stepZ) * RUIN_PILE_CELL;
        }
        level = body.pile[static_cast<std::size_t>(low)];
        body.pile[static_cast<std::size_t>(low)] += weight * RUIN_PILE_BULK / (RUIN_PILE_CELL * RUIN_PILE_CELL);
        body.groundChanged = true;
    }
    chunk.goalPosition.y = level + thin * 0.8f;
    chunk.goalTurn = layFlat(shape.half, piece);
    chunk.fromPosition = chunk.position;
    chunk.fromTurn = chunk.turn;
    chunk.timer = 0.0f;
    chunk.span = RUIN_SETTLE * (0.8f + 0.8f * jitter(piece));
    chunk.state = CHUNK_SETTLING;
}

void RuinDebris::settle(RuinChunk& chunk, float delta) const
{
    chunk.timer += delta;
    const float share = std::min(1.0f, chunk.timer / chunk.span);
    const float eased = share * share * (3.0f - 2.0f * share);
    chunk.position = chunk.fromPosition.lerp(chunk.goalPosition, eased);
    chunk.turn = chunk.fromTurn.slerp(chunk.goalTurn, eased);
    if (share >= 1.0f)
    {
        chunk.state = CHUNK_RESTING;
    }
}

int RuinDebris::findFloor(
    const RuinFrame& frame, const RuinBody& body, const godot::Vector3& at, float bottom) const
{
    const float stepX = (frame.maxX - frame.minX) / static_cast<float>(frame.baysX);
    const float stepZ = (frame.maxZ - frame.minZ) / static_cast<float>(frame.baysZ);
    const int bayX = static_cast<int>(std::floor((at.x - frame.minX) / stepX));
    const int bayZ = static_cast<int>(std::floor((at.z - frame.minZ) / stepZ));
    if (bayX < 0 || bayZ < 0 || bayX >= frame.baysX || bayZ >= frame.baysZ)
    {
        return -1;
    }
    // shortcut: 기울어 걸린 슬래브는 잔해를 받지 않고 통과시킨다. 겹쳐 보여 거슬리면 비탈로 미끄러지게 한다.
    const std::size_t bay = static_cast<std::size_t>(bayZ * frame.baysX + bayX);
    for (int storey = frame.bayStoreys[bay] - 1; storey >= 0; --storey)
    {
        const int slab = frame.slabOf[static_cast<std::size_t>(storey) * frame.bayStoreys.size() + bay];
        const RuinElement& element = frame.elements[static_cast<std::size_t>(slab)];
        const bool stands = body.state[static_cast<std::size_t>(slab)] == RUIN_STANDING;
        if (stands && element.center.y + element.half.y <= bottom + LAND_GAP)
        {
            return slab;
        }
    }
    return -1;
}

float RuinDebris::floorTop(const RuinFrame& frame, const RuinBody& body, int slab) const
{
    const RuinElement& element = frame.elements[static_cast<std::size_t>(slab)];
    const float area = static_cast<float>(element.half.x * element.half.z) * 4.0f;
    return element.center.y + element.half.y
        + body.rubble[static_cast<std::size_t>(slab)] * RUIN_PILE_BULK / std::max(area, 0.1f);
}

int RuinDebris::pileCell(const RuinFrame& frame, const RuinBody& body, float x, float z) const
{
    const int cellX = static_cast<int>((x - frame.minX + RUIN_PILE_MARGIN) / RUIN_PILE_CELL);
    const int cellZ = static_cast<int>((z - frame.minZ + RUIN_PILE_MARGIN) / RUIN_PILE_CELL);
    return std::clamp(cellZ, 0, body.pileDepth - 1) * body.pileWidth + std::clamp(cellX, 0, body.pileWidth - 1);
}

int RuinDebris::rollDown(const RuinBody& body, int cell) const
{
    int here = cell;
    for (int roll = 0; roll < ROLL_STEPS; ++roll)
    {
        int low = here;
        for (std::size_t side = 0; side < RUIN_SIDES; ++side)
        {
            const int x = here % body.pileWidth + RUIN_SIDE_X[side];
            const int z = here / body.pileWidth + RUIN_SIDE_Z[side];
            if (x < 0 || z < 0 || x >= body.pileWidth || z >= body.pileDepth)
            {
                continue;
            }
            const int next = z * body.pileWidth + x;
            if (body.pile[static_cast<std::size_t>(next)] < body.pile[static_cast<std::size_t>(low)])
            {
                low = next;
            }
        }
        if (body.pile[static_cast<std::size_t>(here)] - body.pile[static_cast<std::size_t>(low)] < ROLL_HEIGHT)
        {
            break;
        }
        here = low;
    }
    return here;
}

godot::Quaternion RuinDebris::layFlat(const godot::Vector3& half, int piece) const
{
    const godot::Vector3 right(1.0f, 0.0f, 0.0f);
    const godot::Vector3 up(0.0f, 1.0f, 0.0f);
    const godot::Vector3 front(0.0f, 0.0f, 1.0f);
    godot::Quaternion flat;
    if (half.x <= half.z && half.x < half.y)
    {
        flat = godot::Quaternion(front, HALF_TURN);
    }
    else if (half.z < half.y)
    {
        flat = godot::Quaternion(right, HALF_TURN);
    }
    const godot::Quaternion yaw(up, (jitter(piece + 5) - 0.5f) * 1.4f);
    const godot::Quaternion tilt(right, (jitter(piece + 6) - 0.5f) * 0.5f);
    const godot::Quaternion roll(front, (jitter(piece + 7) - 0.5f) * 0.5f);
    return (yaw * tilt * roll * flat).normalized();
}

float RuinDebris::pieceWeight(const RuinModel& model, int piece) const
{
    const RuinPiece& shape = model.frame.pieces[static_cast<std::size_t>(piece)];
    const RuinElement& element = model.frame.elements[static_cast<std::size_t>(shape.element)];
    return element.weight / static_cast<float>(element.pieceCount);
}

float RuinDebris::jitter(int seed) const
{
    std::uint32_t h = static_cast<std::uint32_t>(seed) * 2654435761u;
    h ^= h >> 15;
    return static_cast<float>(h & 0xFFFFu) / 65535.0f;
}
