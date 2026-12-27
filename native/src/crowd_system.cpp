#include "crowd_system.hpp"

#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

#include <algorithm>
#include <cmath>

constexpr float UNIT_HEIGHT = 1.8f;

constexpr float MAX_MOVE_STEP = 1.0f / 30.0f;

void CrowdSystem::configureLods(const godot::PackedFloat32Array& minPixels, const godot::PackedInt32Array& capacities)
{
    ERR_FAIL_COND_MSG(minPixels.size() != LOD_COUNT || capacities.size() != LOD_COUNT,
        "configure_lods() needs one value per LOD level.");

    for (int lod = 0; lod < LOD_COUNT; ++lod)
    {
        rules[lod] = LodRule{ minPixels[lod], capacities[lod] };
    }
}

void CrowdSystem::setFormation(int group, float speed, float spacing, bool scatter)
{
    ERR_FAIL_COND(group < 0);
    mover.setFormation(groups, group, speed, spacing, scatter);
}

void CrowdSystem::addUnits(int kind, int group, const godot::Vector3& center, int count)
{
    ERR_FAIL_COND(group < 0 || kind < 0 || kind >= UNIT_KIND_COUNT);
    mover.addUnits(crowd, groups, kind, group, center.x, center.z, count);
}

int CrowdSystem::removeUnits(int group, int count)
{
    return mover.removeUnits(crowd, groups, group, count);
}

int CrowdSystem::mutateUnits(int group, int kind, int count)
{
    ERR_FAIL_COND_V(!isZombieKind(kind), 0);
    return mover.mutate(crowd, group, kind, count);
}

bool CrowdSystem::isZombieKind(int kind) const
{
    return kind >= 0 && kind < UNIT_KIND_COUNT && KIND_IS_ZOMBIE[static_cast<std::size_t>(kind)];
}

void CrowdSystem::setGroupTarget(int group, const godot::Vector3& target)
{
    ERR_FAIL_COND(group < 0);
    mover.setTarget(groups, group, target.x, target.z);
    // 새 명령을 받으면 전투로 빈 자리를 메워 대열을 다시 짠다.
    mover.regroup(crowd, groups, group);
    mover.startOrder(crowd, group);
}

godot::Vector3 CrowdSystem::getGroupCenter(int group) const
{
    float x = 0.0f;
    float z = 0.0f;
    mover.findCenter(crowd, group, x, z);
    return godot::Vector3(x, 0.0f, z);
}

int CrowdSystem::getGroupSize(int group) const
{
    return mover.countGroup(crowd, group);
}

bool CrowdSystem::isGroupMoving(int group) const
{
    return mover.isMoving(crowd, groups, bodies, nav, group);
}

int CrowdSystem::getUnitCount() const
{
    return static_cast<int>(crowd.x.size());
}

int CrowdSystem::addObstacle(const godot::Vector3& center, const godot::Vector2& size, float yaw, bool cover,
    float height)
{
    return nav.addObstacle(center.x, center.z, size.x, size.y, yaw, cover, height);
}

void CrowdSystem::removeObstacle(int index)
{
    nav.removeObstacle(index);
}

void CrowdSystem::addPost(const godot::Vector3& center, float width)
{
    nav.addPost(center.x, center.z, width);
}

void CrowdSystem::setBodies(const godot::PackedFloat32Array& values)
{
    ERR_FAIL_COND(values.size() % BODY_FIELDS != 0);
    bodies.setBodies(toBoxes(values));
}

void CrowdSystem::setVehicles(const godot::PackedFloat32Array& values)
{
    ERR_FAIL_COND(values.size() % BODY_FIELDS != 0);
    combat.setVehicles(toBoxes(values));
}

std::vector<NavObstacle> CrowdSystem::toBoxes(const godot::PackedFloat32Array& values) const
{
    std::vector<NavObstacle> list;
    for (std::int64_t i = 0; i < values.size(); i += BODY_FIELDS)
    {
        list.push_back(nav.makeBox(values[i], values[i + 1], values[i + 3], values[i + 4], values[i + 2]));
    }
    return list;
}

godot::PackedFloat32Array CrowdSystem::getVehicleBites() const
{
    return toPacked(combat.getVehicleBites());
}

godot::PackedFloat32Array CrowdSystem::getVehicleBlasts() const
{
    return toPacked(combat.getVehicleBlasts());
}

godot::PackedFloat32Array CrowdSystem::getBlastEvents() const
{
    return toPacked(combat.getBlastEvents());
}

godot::Vector3 CrowdSystem::pushOut(const godot::Vector3& point) const
{
    float x = point.x;
    float z = point.z;
    nav.pushOut(x, z, UNIT_RADIUS);
    return godot::Vector3(x, point.y, z);
}

void CrowdSystem::clearObstacles()
{
    nav.clear();
}

int CrowdSystem::getObstacleCount() const
{
    return nav.getObstacleCount();
}

int CrowdSystem::getCoverCount() const
{
    int count = 0;
    for (const CoverPoint& point : nav.getCover())
    {
        if (point.valid)
        {
            ++count;
        }
    }
    return count;
}

bool CrowdSystem::isNavBlocked(const godot::Vector3& point) const
{
    return nav.isBlocked(point.x, point.z);
}

void CrowdSystem::setProfiling(bool on)
{
    profiler.setEnabled(on);
}

godot::Dictionary CrowdSystem::takeProfile()
{
    godot::Dictionary result;
    for (int section = 0; section < PROFILE_COUNT; ++section)
    {
        result[PROFILE_NAMES[static_cast<std::size_t>(section)]] = profiler.getMilliseconds(section);
    }
    for (int kind = 0; kind < TALLY_COUNT; ++kind)
    {
        result[TALLY_NAMES[static_cast<std::size_t>(kind)]] = profiler.getTally(kind);
    }
    profiler.reset();
    return result;
}

void CrowdSystem::update(float delta)
{
    const double cohesionStart = profiler.start();
    cohesion.update(crowd, groups, nav, cohesionData);
    profiler.stop(PROFILE_COHESION, cohesionStart);
    // 한 번에 멀리 움직이면 서로 깊이 겹치므로 배속이 높거나 프레임이 느릴 때는 나눠 움직인다.
    const int steps = std::max(1, static_cast<int>(std::ceil(delta / MAX_MOVE_STEP - 0.01f)));
    const float step = delta / static_cast<float>(steps);
    for (int i = 0; i < steps; ++i)
    {
        const double moveStart = profiler.start();
        bodies.begin(crowd);
        mover.update(crowd, groups, cohesionData, bodies, nav, step, profiler);
        profiler.stop(PROFILE_MOVE, moveStart);
        bodies.resolve(crowd, nav, step, profiler);
    }
}

void CrowdSystem::updateCombat(float delta, bool hasAmmo)
{
    const double started = profiler.start();
    combat.update(crowd, groups, hasAmmo, delta);
    mover.removeDead(crowd);
    profiler.stop(PROFILE_COMBAT, started);
}

void CrowdSystem::addStrike(const godot::Vector3& from, const godot::Vector3& at, float radius, float damage,
    bool loud, bool hostile)
{
    ERR_FAIL_COND(radius <= 0.0f);
    combat.addStrike(Strike{ from.x, from.z, at.x, at.z, radius, damage, loud, hostile });
}

godot::PackedVector2Array CrowdSystem::getKindNear(int kind, const godot::Vector3& center, float radius) const
{
    godot::PackedVector2Array found;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const float dx = crowd.x[i] - center.x;
        const float dz = crowd.z[i] - center.z;
        if (crowd.kind[i] == kind && crowd.agent.hp[i] > 0.0f && dx * dx + dz * dz <= radius * radius)
        {
            found.push_back(godot::Vector2(crowd.x[i], crowd.z[i]));
        }
    }
    return found;
}

godot::PackedVector2Array CrowdSystem::getZombiesNear(const godot::Vector3& center, float radius) const
{
    godot::PackedVector2Array found;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        const float dx = crowd.x[i] - center.x;
        const float dz = crowd.z[i] - center.z;
        if (KIND_IS_ZOMBIE[crowd.kind[i]] && crowd.agent.hp[i] > 0.0f && dx * dx + dz * dz <= radius * radius)
        {
            found.push_back(godot::Vector2(crowd.x[i], crowd.z[i]));
        }
    }
    return found;
}

godot::PackedVector3Array CrowdSystem::findAirTargets(const godot::Vector3& from, float heading, float arc,
    float range)
{
    godot::PackedVector3Array found;
    ERR_FAIL_COND_V(range <= 0.0f, found);
    const AirTargets targets = airGunner.pick(crowd, from.x, from.z, heading, arc, range);
    if (targets.clusterCount > 0)
    {
        found.push_back(godot::Vector3(targets.nearestX, targets.nearestGap, targets.nearestZ));
        found.push_back(godot::Vector3(targets.clusterX, static_cast<float>(targets.clusterCount), targets.clusterZ));
    }
    return found;
}

godot::PackedVector3Array CrowdSystem::findPath(const godot::Vector3& from, const godot::Vector3& to)
{
    godot::PackedVector3Array points;
    std::vector<float> path;
    if (!nav.findPath(from.x, from.z, to.x, to.z, path))
    {
        return points;
    }
    for (std::size_t i = 0; i + 1 < path.size(); i += 2)
    {
        points.push_back(godot::Vector3(path[i], 0.0f, path[i + 1]));
    }
    return points;
}

void CrowdSystem::setGroupSkill(int group, float skill)
{
    ERR_FAIL_COND(group < 0);
    mover.setSkill(groups, group, skill);
}

void CrowdSystem::setCombatSeed(int seed)
{
    combat.setSeed(seed);
}

int CrowdSystem::getCombatDeaths(int group) const
{
    return combat.getDeaths(group);
}

int CrowdSystem::getCombatShots(int group) const
{
    return combat.getShots(group);
}

int CrowdSystem::getCombatKills(int group) const
{
    return combat.getKills(group);
}

godot::PackedFloat32Array CrowdSystem::getDeathEvents() const
{
    return toPacked(combat.getDeathEvents());
}

godot::PackedFloat32Array CrowdSystem::getShotEvents() const
{
    return toPacked(combat.getShotEvents());
}

godot::PackedFloat32Array CrowdSystem::getShoutEvents() const
{
    return toPacked(combat.getShoutEvents());
}

int CrowdSystem::getAlertedZombieCount() const
{
    return combat.countAlertedZombies(crowd);
}

godot::PackedFloat32Array CrowdSystem::toPacked(const std::vector<float>& values) const
{
    godot::PackedFloat32Array result;
    result.resize(static_cast<std::int64_t>(values.size()));
    for (std::size_t i = 0; i < values.size(); ++i)
    {
        result.set(static_cast<std::int64_t>(i), values[i]);
    }
    return result;
}

int CrowdSystem::getGroupStateCount(int group, int state) const
{
    int count = 0;
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (crowd.group[i] == group && crowd.kind[i] <= UNIT_KIND_ENGINEER
            && crowd.agent.state[i] == state)
        {
            ++count;
        }
    }
    return count;
}

void CrowdSystem::updateVision(const godot::PackedVector3Array& spotters)
{
    std::vector<Spotter> list;
    for (const godot::Vector3& spotter : spotters)
    {
        list.push_back(Spotter{ spotter.x, spotter.z, spotter.y });
    }
    const double started = profiler.start();
    vision.update(crowd, list);
    profiler.stop(PROFILE_VISION, started);
}

bool CrowdSystem::isSeen(const godot::Vector3& point) const
{
    return vision.isSeen(point.x, point.z);
}

godot::PackedByteArray CrowdSystem::getVision() const
{
    return toBytes(vision.getCells());
}

godot::PackedVector3Array CrowdSystem::getZombieDensity() const
{
    std::vector<std::uint8_t> counts;
    vision.countZombies(crowd, counts);
    godot::PackedVector3Array filled;
    for (int cell = 0; cell < static_cast<int>(counts.size()); ++cell)
    {
        const std::uint8_t count = counts[static_cast<std::size_t>(cell)];
        if (count > 0)
        {
            filled.push_back(godot::Vector3(static_cast<float>(MAP_ORIGIN_X + cell % VISION_WIDTH * VISION_CELL),
                static_cast<float>(count), static_cast<float>(MAP_ORIGIN_Z + cell / VISION_WIDTH * VISION_CELL)));
        }
    }
    return filled;
}

godot::PackedByteArray CrowdSystem::toBytes(const std::vector<std::uint8_t>& values) const
{
    godot::PackedByteArray result;
    result.resize(static_cast<std::int64_t>(values.size()));
    std::copy(values.begin(), values.end(), result.ptrw());
    return result;
}

void CrowdSystem::setUnitClips(int kind, const godot::PackedFloat32Array& table)
{
    ERR_FAIL_COND(kind < 0 || kind >= UNIT_KIND_COUNT);
    ERR_FAIL_COND_MSG(table.size() != POSE_COUNT * CLIP_FIELDS, "set_unit_clips() needs POSE_COUNT * 4 values.");
    animator.setClips(kind, table);
}

void CrowdSystem::updateRender(godot::Camera3D* camera, float viewportHeight, float delta)
{
    ERR_FAIL_NULL(camera);
    const double started = profiler.start();

    culler.computeScreenPixels(
        crowd,
        camera->get_camera_projection(),
        camera->get_global_transform().affine_inverse(),
        viewportHeight,
        UNIT_HEIGHT,
        lodData.screenPixels);
    lodData.lod.resize(crowd.x.size(), LOD_HIDDEN);
    for (std::size_t i = 0; i < crowd.x.size(); ++i)
    {
        if (KIND_IS_ZOMBIE[crowd.kind[i]] && !vision.isSeen(crowd.x[i], crowd.z[i]))
        {
            lodData.screenPixels[i] = 0.0f;
        }
    }

    selector.selectLods(rules, lodData);
    animator.advance(crowd, delta);
    writer.write(crowd, lodData.lod, animator.getFrames());
    profiler.stop(PROFILE_RENDER, started);
}

godot::PackedFloat32Array CrowdSystem::getBuffer(int kind, int lod) const
{
    ERR_FAIL_COND_V(!isValidSlot(kind, lod), godot::PackedFloat32Array());
    return writer.getBuffer(kind, lod);
}

int CrowdSystem::getVisibleCount(int kind, int lod) const
{
    ERR_FAIL_COND_V(!isValidSlot(kind, lod), 0);
    return writer.getCount(kind, lod);
}

int CrowdSystem::getCapacity(int kind, int lod) const
{
    ERR_FAIL_COND_V(!isValidSlot(kind, lod), 0);
    return writer.getCapacity(kind, lod);
}

bool CrowdSystem::isValidSlot(int kind, int lod) const
{
    return kind >= 0 && kind < UNIT_KIND_COUNT && lod >= 0 && lod < LOD_COUNT;
}

void CrowdSystem::_bind_methods()
{
    using godot::ClassDB;
    using godot::D_METHOD;

    ClassDB::bind_method(D_METHOD("configure_lods", "min_pixels", "capacities"), &CrowdSystem::configureLods);
    ClassDB::bind_method(D_METHOD("set_formation", "group", "speed", "spacing", "scatter"), &CrowdSystem::setFormation);
    ClassDB::bind_method(D_METHOD("add_units", "kind", "group", "center", "count"), &CrowdSystem::addUnits);
    ClassDB::bind_method(D_METHOD("remove_units", "group", "count"), &CrowdSystem::removeUnits);
    ClassDB::bind_method(D_METHOD("mutate_units", "group", "kind", "count"), &CrowdSystem::mutateUnits);
    ClassDB::bind_method(D_METHOD("is_zombie_kind", "kind"), &CrowdSystem::isZombieKind);
    ClassDB::bind_method(D_METHOD("remove_obstacle", "index"), &CrowdSystem::removeObstacle);
    ClassDB::bind_method(D_METHOD("set_vehicles", "values"), &CrowdSystem::setVehicles);
    ClassDB::bind_method(D_METHOD("get_vehicle_bites"), &CrowdSystem::getVehicleBites);
    ClassDB::bind_method(D_METHOD("get_vehicle_blasts"), &CrowdSystem::getVehicleBlasts);
    ClassDB::bind_method(D_METHOD("get_blast_events"), &CrowdSystem::getBlastEvents);
    ClassDB::bind_method(D_METHOD("set_group_target", "group", "target"), &CrowdSystem::setGroupTarget);
    ClassDB::bind_method(D_METHOD("get_group_center", "group"), &CrowdSystem::getGroupCenter);
    ClassDB::bind_method(D_METHOD("get_group_size", "group"), &CrowdSystem::getGroupSize);
    ClassDB::bind_method(D_METHOD("is_group_moving", "group"), &CrowdSystem::isGroupMoving);
    ClassDB::bind_method(D_METHOD("get_unit_count"), &CrowdSystem::getUnitCount);
    ClassDB::bind_method(D_METHOD("set_profiling", "on"), &CrowdSystem::setProfiling);
    ClassDB::bind_method(D_METHOD("take_profile"), &CrowdSystem::takeProfile);
    ClassDB::bind_method(D_METHOD("update", "delta"), &CrowdSystem::update);
    ClassDB::bind_method(D_METHOD("update_combat", "delta", "has_ammo"), &CrowdSystem::updateCombat);
    ClassDB::bind_method(D_METHOD("add_strike", "from", "at", "radius", "damage", "loud", "hostile"),
        &CrowdSystem::addStrike, DEFVAL(false));
    ClassDB::bind_method(D_METHOD("get_zombies_near", "center", "radius"), &CrowdSystem::getZombiesNear);
    ClassDB::bind_method(D_METHOD("get_kind_near", "kind", "center", "radius"), &CrowdSystem::getKindNear);
    ClassDB::bind_method(D_METHOD("find_air_targets", "from", "heading", "arc", "range"),
        &CrowdSystem::findAirTargets);
    ClassDB::bind_method(D_METHOD("find_path", "from", "to"), &CrowdSystem::findPath);
    ClassDB::bind_method(D_METHOD("set_group_skill", "group", "skill"), &CrowdSystem::setGroupSkill);
    ClassDB::bind_method(D_METHOD("set_combat_seed", "seed"), &CrowdSystem::setCombatSeed);
    ClassDB::bind_method(D_METHOD("get_combat_deaths", "group"), &CrowdSystem::getCombatDeaths);
    ClassDB::bind_method(D_METHOD("get_combat_shots", "group"), &CrowdSystem::getCombatShots);
    ClassDB::bind_method(D_METHOD("get_combat_kills", "group"), &CrowdSystem::getCombatKills);
    ClassDB::bind_method(D_METHOD("get_death_events"), &CrowdSystem::getDeathEvents);
    ClassDB::bind_method(D_METHOD("get_shot_events"), &CrowdSystem::getShotEvents);
    ClassDB::bind_method(D_METHOD("get_shout_events"), &CrowdSystem::getShoutEvents);
    ClassDB::bind_method(D_METHOD("get_alerted_zombie_count"), &CrowdSystem::getAlertedZombieCount);
    ClassDB::bind_method(D_METHOD("add_obstacle", "center", "size", "yaw", "cover", "height"),
        &CrowdSystem::addObstacle, DEFVAL(3.0f));
    ClassDB::bind_method(D_METHOD("add_post", "center", "width"), &CrowdSystem::addPost);
    ClassDB::bind_method(D_METHOD("set_bodies", "values"), &CrowdSystem::setBodies);
    ClassDB::bind_method(D_METHOD("push_out", "point"), &CrowdSystem::pushOut);
    ClassDB::bind_method(D_METHOD("clear_obstacles"), &CrowdSystem::clearObstacles);
    ClassDB::bind_method(D_METHOD("get_obstacle_count"), &CrowdSystem::getObstacleCount);
    ClassDB::bind_method(D_METHOD("get_cover_count"), &CrowdSystem::getCoverCount);
    ClassDB::bind_method(D_METHOD("is_nav_blocked", "point"), &CrowdSystem::isNavBlocked);
    ClassDB::bind_method(D_METHOD("get_group_state_count", "group", "state"), &CrowdSystem::getGroupStateCount);
    ClassDB::bind_method(D_METHOD("update_vision", "spotters"), &CrowdSystem::updateVision);
    ClassDB::bind_method(D_METHOD("is_seen", "point"), &CrowdSystem::isSeen);
    ClassDB::bind_method(D_METHOD("get_vision"), &CrowdSystem::getVision);
    ClassDB::bind_method(D_METHOD("get_zombie_density"), &CrowdSystem::getZombieDensity);
    ClassDB::bind_method(D_METHOD("set_unit_clips", "kind", "table"), &CrowdSystem::setUnitClips);
    ClassDB::bind_method(D_METHOD("update_render", "camera", "viewport_height", "delta"), &CrowdSystem::updateRender);
    ClassDB::bind_method(D_METHOD("get_buffer", "kind", "lod"), &CrowdSystem::getBuffer);
    ClassDB::bind_method(D_METHOD("get_visible_count", "kind", "lod"), &CrowdSystem::getVisibleCount);
    ClassDB::bind_method(D_METHOD("get_capacity", "kind", "lod"), &CrowdSystem::getCapacity);

    BIND_CONSTANT(UNIT_KIND_COUNT);
    BIND_CONSTANT(SHOT_EVENT_FIELDS);
    BIND_CONSTANT(DEATH_EVENT_FIELDS);
    BIND_CONSTANT(BLAST_EVENT_FIELDS);
    BIND_CONSTANT(LOD_COUNT);
    BIND_CONSTANT(MAP_ORIGIN_X);
    BIND_CONSTANT(MAP_ORIGIN_Z);
    BIND_CONSTANT(MAP_SIZE_X);
    BIND_CONSTANT(MAP_SIZE_Z);
    BIND_CONSTANT(VISION_WIDTH);
    BIND_CONSTANT(VISION_HEIGHT);
    BIND_CONSTANT(POSE_COUNT);
    BIND_CONSTANT(CLIP_FIELDS);
    BIND_CONSTANT(POSE_IDLE);
    BIND_CONSTANT(POSE_MOVE);
    BIND_CONSTANT(POSE_FIRE);
    BIND_CONSTANT(POSE_FIRE_MOVE);
    BIND_CONSTANT(POSE_RELOAD);
    BIND_CONSTANT(POSE_WOUNDED);
    BIND_CONSTANT(POSE_WORK);
    BIND_CONSTANT(POSE_ATTACK);
    BIND_CONSTANT(POSE_SEARCH);
    BIND_CONSTANT(POSE_ALERT);
    BIND_CONSTANT(POSE_DIVE);
    BIND_CONSTANT(POSE_COVER);
    BIND_CONSTANT(POSE_COVER_FIRE);
    BIND_CONSTANT(POSE_RADIO);
    BIND_CONSTANT(POSE_LISTEN);
    BIND_CONSTANT(POSE_BANDAGE);
    BIND_CONSTANT(POSE_WOUNDED_SIT);
    BIND_CONSTANT(BODY_FIELDS);
    BIND_CONSTANT(SOLDIER_ADVANCE);
    BIND_CONSTANT(SOLDIER_FIRE);
    BIND_CONSTANT(SOLDIER_RELOAD);
}
