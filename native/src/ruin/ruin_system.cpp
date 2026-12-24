#include "ruin_system.hpp"

#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

#include <algorithm>
#include <cmath>
#include <cstring>

int RuinSystem::addModel(const godot::Array& surfaces)
{
    // 표면마다 삼각형 꼭짓점을 위치 3, 법선 3, UV 2로 편다.
    std::vector<std::vector<float>> sources;
    std::vector<godot::Vector3> outline;
    for (std::int64_t s = 0; s < surfaces.size(); ++s)
    {
        const godot::Array arrays = surfaces[s];
        const godot::PackedVector3Array points = arrays[godot::Mesh::ARRAY_VERTEX];
        const godot::PackedVector3Array normals = arrays[godot::Mesh::ARRAY_NORMAL];
        const godot::PackedVector2Array uvs = arrays[godot::Mesh::ARRAY_TEX_UV];
        const godot::PackedInt32Array indices = arrays[godot::Mesh::ARRAY_INDEX];
        std::int64_t count = indices.size();
        if (count == 0)
        {
            count = points.size();
        }
        std::vector<float> corners;
        for (std::int64_t c = 0; c < count; ++c)
        {
            std::int64_t v = c;
            if (!indices.is_empty())
            {
                v = indices[c];
            }
            godot::Vector3 normal(0.0f, 1.0f, 0.0f);
            if (v < normals.size())
            {
                normal = normals[v];
            }
            godot::Vector2 uv;
            if (v < uvs.size())
            {
                uv = uvs[v];
            }
            const godot::Vector3 point = points[v];
            outline.push_back(point);
            corners.insert(corners.end(), { point.x, point.y, point.z, normal.x, normal.y, normal.z, uv.x, uv.y });
        }
        sources.push_back(std::move(corners));
    }
    RuinModel model;
    model.frame = framer.plan(outline);
    for (const std::vector<float>& corners : sources)
    {
        mesher.addSkin(model, corners);
    }
    mesher.finish(model);
    solver.measure(model);
    models.push_back(std::move(model));
    return static_cast<int>(models.size()) - 1;
}

godot::Array RuinSystem::getModelArrays(int index, int surface) const
{
    godot::Array arrays;
    ERR_FAIL_INDEX_V(index, static_cast<int>(models.size()), arrays);
    const RuinModel& model = models[static_cast<std::size_t>(index)];
    ERR_FAIL_INDEX_V(surface, static_cast<int>(model.surfaces.size()), arrays);
    const std::vector<float>& corners = model.surfaces[static_cast<std::size_t>(surface)].corners;

    const std::int64_t count = static_cast<std::int64_t>(corners.size() / RUIN_CORNER);
    godot::PackedVector3Array points;
    godot::PackedVector3Array normals;
    godot::PackedVector2Array uvs;
    godot::PackedFloat32Array custom; // 덩어리 중심 x, y, z와 번호
    points.resize(count);
    normals.resize(count);
    uvs.resize(count);
    custom.resize(count * 4);
    for (std::int64_t c = 0; c < count; ++c)
    {
        const float* p = &corners[static_cast<std::size_t>(c) * RUIN_CORNER];
        const RuinPiece& piece = model.frame.pieces[static_cast<std::size_t>(p[8] + 0.5f)];
        points.set(c, godot::Vector3(p[0], p[1], p[2]));
        normals.set(c, godot::Vector3(p[3], p[4], p[5]));
        uvs.set(c, godot::Vector2(p[6], p[7]));
        custom.set(c * 4, piece.center.x);
        custom.set(c * 4 + 1, piece.center.y);
        custom.set(c * 4 + 2, piece.center.z);
        custom.set(c * 4 + 3, p[8]);
    }
    arrays.resize(godot::Mesh::ARRAY_MAX);
    arrays[godot::Mesh::ARRAY_VERTEX] = points;
    arrays[godot::Mesh::ARRAY_NORMAL] = normals;
    arrays[godot::Mesh::ARRAY_TEX_UV] = uvs;
    arrays[godot::Mesh::ARRAY_CUSTOM0] = custom;
    return arrays;
}

int RuinSystem::addSite(const godot::Transform3D& placement, const godot::AABB& bounds, float toughness)
{
    const float yaw = placement.basis.get_euler().y;
    const godot::Vector3 scale = placement.basis.get_scale();
    const godot::Vector3 center = placement.xform(bounds.get_center());
    RuinSite site;
    site.x = center.x;
    site.z = center.z;
    site.halfX = bounds.size.x * scale.x * 0.5f;
    site.halfZ = bounds.size.z * scale.z * 0.5f;
    site.cosA = std::cos(yaw);
    site.sinA = std::sin(yaw);
    site.yaw = yaw;
    site.scale = scale.x;
    site.originX = placement.origin.x;
    site.originZ = placement.origin.z;
    site.toughness = std::max(toughness, 1.0f);
    sites.push_back(site);
    return static_cast<int>(sites.size()) - 1;
}

godot::PackedInt32Array RuinSystem::findSites(const godot::Vector3& at, float radius) const
{
    godot::PackedInt32Array found;
    for (std::size_t i = 0; i < sites.size(); ++i)
    {
        if (!sites[i].gone && solver.distanceTo(sites[i], at.x, at.z) < radius)
        {
            found.push_back(static_cast<int>(i));
        }
    }
    return found;
}

bool RuinSystem::hasBody(int site) const
{
    return isSite(site) && sites[static_cast<std::size_t>(site)].body.model >= 0;
}

void RuinSystem::attachBody(int site, int model)
{
    ERR_FAIL_COND(!isSite(site) || hasBody(site));
    ERR_FAIL_INDEX(model, static_cast<int>(models.size()));
    RuinBody& body = sites[static_cast<std::size_t>(site)].body;
    solver.begin(models[static_cast<std::size_t>(model)], body, model);
    debris.begin(models[static_cast<std::size_t>(model)], body);
    active.push_back(site);
    changed.push_back(site);
}

void RuinSystem::hitSite(int index, const godot::Vector3& at, float radius, float damage)
{
    ERR_FAIL_COND(!hasBody(index));
    RuinSite& site = sites[static_cast<std::size_t>(index)];
    const RuinModel& model = models[static_cast<std::size_t>(site.body.model)];
    std::vector<RuinRelease> released;
    solver.hit(model, site, at, radius, damage, released);
    debris.release(model, site.body, released);
    changed.push_back(index);
    if (site.body.stressed && std::find(active.begin(), active.end(), index) == active.end())
    {
        active.push_back(index);
    }
}

void RuinSystem::removeSite(int site)
{
    ERR_FAIL_COND(!isSite(site));
    sites[static_cast<std::size_t>(site)].gone = true;
}

void RuinSystem::step(float delta)
{
    for (std::size_t a = active.size(); a > 0; --a)
    {
        if (!stepSite(active[a - 1], delta))
        {
            active[a - 1] = active.back();
            active.pop_back();
        }
    }
}

bool RuinSystem::stepSite(int index, float delta)
{
    RuinSite& site = sites[static_cast<std::size_t>(index)];
    RuinBody& body = site.body;
    const RuinModel& model = models[static_cast<std::size_t>(body.model)];
    if (body.moving)
    {
        std::vector<RuinImpact> hits;
        debris.step(model, body, delta, hits);
        addImpacts(site, hits);
        changed.push_back(index);
    }
    body.pause += delta;
    if (body.stressed && body.pause >= RUIN_SOLVE_STEP)
    {
        std::vector<RuinRelease> released;
        solver.step(model, body, body.pause, released);
        debris.release(model, body, released);
        body.pause = 0.0f;
        changed.push_back(index);
        const float standing = solver.remaining(model, body, false);
        if (!body.collapsed && standing < RUIN_COLLAPSED)
        {
            body.collapsed = true;
            collapsed.push_back(index);
        }
        if (standing < RUIN_EMPTY)
        {
            site.gone = true;
        }
    }
    if (body.groundChanged && !body.moving)
    {
        body.groundChanged = false;
        ground.push_back(index);
    }
    return body.moving || body.stressed;
}

void RuinSystem::addImpacts(const RuinSite& site, const std::vector<RuinImpact>& hits)
{
    for (const RuinImpact& hit : hits)
    {
        const float x = static_cast<float>(hit.at.x) * site.scale;
        const float z = static_cast<float>(hit.at.z) * site.scale;
        impacts.insert(impacts.end(),
            { site.originX + x * site.cosA + z * site.sinA, static_cast<float>(hit.at.y) * site.scale,
                site.originZ - x * site.sinA + z * site.cosA, hit.weight * hit.speed });
    }
}

godot::PackedInt32Array RuinSystem::take(std::vector<int>& list) const
{
    std::sort(list.begin(), list.end());
    list.erase(std::unique(list.begin(), list.end()), list.end());
    godot::PackedInt32Array result;
    for (const int site : list)
    {
        result.push_back(site);
    }
    list.clear();
    return result;
}

godot::PackedInt32Array RuinSystem::takeChanged()
{
    return take(changed);
}

godot::PackedInt32Array RuinSystem::takeCollapsed()
{
    return take(collapsed);
}

godot::PackedInt32Array RuinSystem::takeGroundChanged()
{
    return take(ground);
}

godot::PackedFloat32Array RuinSystem::takeImpacts()
{
    godot::PackedFloat32Array result;
    for (const float value : impacts)
    {
        result.push_back(value);
    }
    impacts.clear();
    return result;
}

godot::PackedByteArray RuinSystem::getState(int index) const
{
    godot::PackedByteArray bytes;
    ERR_FAIL_COND_V(!hasBody(index), bytes);
    const RuinBody& body = sites[static_cast<std::size_t>(index)].body;
    const RuinFrame& frame = models[static_cast<std::size_t>(body.model)].frame;
    const std::size_t texels = body.chunks.size() * RUIN_STATE_TEXELS;
    const std::size_t rows = (texels + RUIN_STATE_WIDTH - 1) / RUIN_STATE_WIDTH;
    std::vector<float> values(rows * RUIN_STATE_WIDTH * 4, 0.0f);
    for (std::size_t i = 0; i < body.chunks.size(); ++i)
    {
        const RuinChunk& chunk = body.chunks[i];
        float* out = &values[i * RUIN_STATE_TEXELS * 4];
        out[0] = chunk.position.x;
        out[1] = chunk.position.y;
        out[2] = chunk.position.z;
        out[3] = body.integrity[static_cast<std::size_t>(frame.pieces[i].element)];
        out[4] = chunk.turn.x;
        out[5] = chunk.turn.y;
        out[6] = chunk.turn.z;
        out[7] = chunk.turn.w;
    }
    bytes.resize(static_cast<std::int64_t>(values.size() * sizeof(float)));
    std::memcpy(bytes.ptrw(), values.data(), values.size() * sizeof(float));
    return bytes;
}

godot::PackedFloat32Array RuinSystem::getGroundBoxes(int index) const
{
    godot::PackedFloat32Array result;
    ERR_FAIL_COND_V(!hasBody(index), result);
    const RuinSite& site = sites[static_cast<std::size_t>(index)];
    for (const float value : groundFinder.findBoxes(models[static_cast<std::size_t>(site.body.model)], site))
    {
        result.push_back(value);
    }
    return result;
}

float RuinSystem::getHealth(int index) const
{
    ERR_FAIL_COND_V(!isSite(index), 0.0f);
    const RuinSite& site = sites[static_cast<std::size_t>(index)];
    if (site.gone)
    {
        return 0.0f;
    }
    if (site.body.model < 0)
    {
        return 1.0f;
    }
    return solver.remaining(models[static_cast<std::size_t>(site.body.model)], site.body, true);
}

bool RuinSystem::isSite(int site) const
{
    return site >= 0 && site < static_cast<int>(sites.size());
}

void RuinSystem::_bind_methods()
{
    using godot::ClassDB;
    using godot::D_METHOD;

    ClassDB::bind_method(D_METHOD("add_model", "surfaces"), &RuinSystem::addModel);
    ClassDB::bind_method(D_METHOD("get_model_arrays", "model", "surface"), &RuinSystem::getModelArrays);
    ClassDB::bind_method(D_METHOD("add_site", "placement", "bounds", "toughness"), &RuinSystem::addSite);
    ClassDB::bind_method(D_METHOD("find_sites", "at", "radius"), &RuinSystem::findSites);
    ClassDB::bind_method(D_METHOD("has_body", "site"), &RuinSystem::hasBody);
    ClassDB::bind_method(D_METHOD("attach_body", "site", "model"), &RuinSystem::attachBody);
    ClassDB::bind_method(D_METHOD("hit_site", "site", "at", "radius", "damage"), &RuinSystem::hitSite);
    ClassDB::bind_method(D_METHOD("remove_site", "site"), &RuinSystem::removeSite);
    ClassDB::bind_method(D_METHOD("step", "delta"), &RuinSystem::step);
    ClassDB::bind_method(D_METHOD("take_changed"), &RuinSystem::takeChanged);
    ClassDB::bind_method(D_METHOD("take_collapsed"), &RuinSystem::takeCollapsed);
    ClassDB::bind_method(D_METHOD("take_ground_changed"), &RuinSystem::takeGroundChanged);
    ClassDB::bind_method(D_METHOD("take_impacts"), &RuinSystem::takeImpacts);
    ClassDB::bind_method(D_METHOD("get_ground_boxes", "site"), &RuinSystem::getGroundBoxes);
    ClassDB::bind_method(D_METHOD("get_state", "site"), &RuinSystem::getState);
    ClassDB::bind_method(D_METHOD("get_health", "site"), &RuinSystem::getHealth);

    BIND_CONSTANT(RUIN_STATE_WIDTH);
    BIND_CONSTANT(RUIN_STATE_TEXELS);
}
