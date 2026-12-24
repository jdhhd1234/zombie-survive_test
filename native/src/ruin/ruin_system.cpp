#include "ruin_system.hpp"

#include <godot_cpp/classes/mesh.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/core/error_macros.hpp>

#include <algorithm>
#include <cmath>
#include <cstring>

int RuinSystem::addModel(const godot::Array& surfaces)
{
    RuinModel model;
    float height = 0.0f;
    for (std::int64_t s = 0; s < surfaces.size(); ++s)
    {
        const godot::Array arrays = surfaces[s];
        const godot::PackedVector3Array points = arrays[godot::Mesh::ARRAY_VERTEX];
        for (std::int64_t v = 0; v < points.size(); ++v)
        {
            height = std::max(height, static_cast<float>(points[v].y));
        }
    }
    const float maxEdge = std::max(RUIN_MAX_EDGE, height * RUIN_EDGE_SHARE);
    for (std::int64_t s = 0; s < surfaces.size(); ++s)
    {
        const godot::Array arrays = surfaces[s];
        const godot::PackedVector3Array points = arrays[godot::Mesh::ARRAY_VERTEX];
        const godot::PackedVector3Array sourceNormals = arrays[godot::Mesh::ARRAY_NORMAL];
        const godot::PackedVector2Array sourceUvs = arrays[godot::Mesh::ARRAY_TEX_UV];
        const godot::PackedInt32Array sourceIndices = arrays[godot::Mesh::ARRAY_INDEX];
        std::vector<float> positions;
        std::vector<float> normals;
        std::vector<float> uvs;
        std::vector<int> indices;
        for (std::int64_t v = 0; v < points.size(); ++v)
        {
            godot::Vector3 normal(0.0f, 1.0f, 0.0f);
            if (v < sourceNormals.size())
            {
                normal = sourceNormals[v];
            }
            godot::Vector2 uv;
            if (v < sourceUvs.size())
            {
                uv = sourceUvs[v];
            }
            positions.insert(positions.end(), { points[v].x, points[v].y, points[v].z });
            normals.insert(normals.end(), { normal.x, normal.y, normal.z });
            uvs.insert(uvs.end(), { uv.x, uv.y });
        }
        for (std::int64_t i = 0; i < sourceIndices.size(); ++i)
        {
            indices.push_back(sourceIndices[i]);
        }
        mesher.addSurface(model, positions, normals, uvs, indices, maxEdge);
    }
    mesher.finish(model);
    models.push_back(std::move(model));
    return static_cast<int>(models.size()) - 1;
}

godot::Array RuinSystem::getModelArrays(int index, int surface) const
{
    godot::Array arrays;
    ERR_FAIL_INDEX_V(index, static_cast<int>(models.size()), arrays);
    const RuinModel& model = models[static_cast<std::size_t>(index)];
    ERR_FAIL_INDEX_V(surface, static_cast<int>(model.surfaces.size()), arrays);
    const RuinSurface& part = model.surfaces[static_cast<std::size_t>(surface)];

    const std::int64_t corners = static_cast<std::int64_t>(part.triangleCount) * 3;
    godot::PackedVector3Array points;
    godot::PackedVector3Array normals;
    godot::PackedVector2Array uvs;
    godot::PackedFloat32Array custom; // 폴리곤 중심 x, y, z와 번호
    points.resize(corners);
    normals.resize(corners);
    uvs.resize(corners);
    custom.resize(corners * 4);
    for (std::int64_t c = 0; c < corners; ++c)
    {
        const std::size_t triangle = static_cast<std::size_t>(part.firstTriangle + c / 3);
        const std::size_t v = static_cast<std::size_t>(part.firstTriangle) * 3 + static_cast<std::size_t>(c);
        points.set(c, godot::Vector3(model.positions[v * 3], model.positions[v * 3 + 1], model.positions[v * 3 + 2]));
        normals.set(c, godot::Vector3(model.normals[v * 3], model.normals[v * 3 + 1], model.normals[v * 3 + 2]));
        uvs.set(c, godot::Vector2(model.uvs[v * 2], model.uvs[v * 2 + 1]));
        custom.set(c * 4, model.centers[triangle * 3]);
        custom.set(c * 4 + 1, model.centers[triangle * 3 + 1]);
        custom.set(c * 4 + 2, model.centers[triangle * 3 + 2]);
        custom.set(c * 4 + 3, static_cast<float>(triangle));
    }
    arrays.resize(godot::Mesh::ARRAY_MAX);
    arrays[godot::Mesh::ARRAY_VERTEX] = points;
    arrays[godot::Mesh::ARRAY_NORMAL] = normals;
    arrays[godot::Mesh::ARRAY_TEX_UV] = uvs;
    arrays[godot::Mesh::ARRAY_CUSTOM0] = custom;
    return arrays;
}

int RuinSystem::getTriangleCount(int model) const
{
    ERR_FAIL_INDEX_V(model, static_cast<int>(models.size()), 0);
    return static_cast<int>(models[static_cast<std::size_t>(model)].areas.size());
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
    site.height = bounds.size.y * scale.y;
    site.cosA = std::cos(yaw);
    site.sinA = std::sin(yaw);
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
    solver.begin(models[static_cast<std::size_t>(model)], sites[static_cast<std::size_t>(site)].body, model);
    active.push_back(site);
    changed.push_back(site);
}

void RuinSystem::hitSite(int index, const godot::Vector3& at, float radius, float damage)
{
    ERR_FAIL_COND(!hasBody(index));
    RuinSite& site = sites[static_cast<std::size_t>(index)];
    const RuinModel& model = models[static_cast<std::size_t>(site.body.model)];
    if (solver.hit(model, site, at.x, at.y, at.z, radius, damage, clock))
    {
        changed.push_back(index);
    }
}

void RuinSystem::removeSite(int site)
{
    ERR_FAIL_COND(!isSite(site));
    sites[static_cast<std::size_t>(site)].gone = true;
}

void RuinSystem::step(float delta)
{
    clock += delta;
    for (std::size_t a = active.size(); a > 0; --a)
    {
        const int index = active[a - 1];
        RuinSite& site = sites[static_cast<std::size_t>(index)];
        const bool standing = site.body.collapseTime < 0.0f;
        if (solver.step(models[static_cast<std::size_t>(site.body.model)], site, clock, delta))
        {
            changed.push_back(index);
        }
        if (standing && site.body.collapseTime >= 0.0f)
        {
            site.gone = true;
            collapsed.push_back(index);
        }
        if (site.body.settled)
        {
            active[a - 1] = active.back();
            active.pop_back();
        }
    }
}

float RuinSystem::getClock() const
{
    return clock;
}

godot::PackedInt32Array RuinSystem::takeChanged()
{
    std::sort(changed.begin(), changed.end());
    changed.erase(std::unique(changed.begin(), changed.end()), changed.end());
    godot::PackedInt32Array result;
    for (const int site : changed)
    {
        result.push_back(site);
    }
    changed.clear();
    return result;
}

godot::PackedInt32Array RuinSystem::takeCollapsed()
{
    godot::PackedInt32Array result;
    for (const int site : collapsed)
    {
        result.push_back(site);
    }
    collapsed.clear();
    return result;
}

godot::PackedByteArray RuinSystem::getState(int index) const
{
    godot::PackedByteArray bytes;
    ERR_FAIL_COND_V(!hasBody(index), bytes);
    const RuinBody& body = sites[static_cast<std::size_t>(index)].body;
    const std::size_t count = body.integrity.size();
    const std::size_t rows = (count + RUIN_STATE_WIDTH - 1) / RUIN_STATE_WIDTH;
    std::vector<float> values(rows * RUIN_STATE_WIDTH * RUIN_STATE_FIELDS, 0.0f);
    for (std::size_t t = 0; t < count; ++t)
    {
        values[t * RUIN_STATE_FIELDS] = body.integrity[t];
        values[t * RUIN_STATE_FIELDS + 1] = body.fallTime[t];
    }
    bytes.resize(static_cast<std::int64_t>(values.size() * sizeof(float)));
    std::memcpy(bytes.ptrw(), values.data(), values.size() * sizeof(float));
    return bytes;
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
    const RuinModel& model = models[static_cast<std::size_t>(site.body.model)];
    return std::max(0.0f, 1.0f - solver.brokenShare(model, site.body) / RUIN_CRITICAL);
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
    ClassDB::bind_method(D_METHOD("get_triangle_count", "model"), &RuinSystem::getTriangleCount);
    ClassDB::bind_method(D_METHOD("add_site", "placement", "bounds", "toughness"), &RuinSystem::addSite);
    ClassDB::bind_method(D_METHOD("find_sites", "at", "radius"), &RuinSystem::findSites);
    ClassDB::bind_method(D_METHOD("has_body", "site"), &RuinSystem::hasBody);
    ClassDB::bind_method(D_METHOD("attach_body", "site", "model"), &RuinSystem::attachBody);
    ClassDB::bind_method(D_METHOD("hit_site", "site", "at", "radius", "damage"), &RuinSystem::hitSite);
    ClassDB::bind_method(D_METHOD("remove_site", "site"), &RuinSystem::removeSite);
    ClassDB::bind_method(D_METHOD("step", "delta"), &RuinSystem::step);
    ClassDB::bind_method(D_METHOD("get_clock"), &RuinSystem::getClock);
    ClassDB::bind_method(D_METHOD("take_changed"), &RuinSystem::takeChanged);
    ClassDB::bind_method(D_METHOD("take_collapsed"), &RuinSystem::takeCollapsed);
    ClassDB::bind_method(D_METHOD("get_state", "site"), &RuinSystem::getState);
    ClassDB::bind_method(D_METHOD("get_health", "site"), &RuinSystem::getHealth);

    BIND_CONSTANT(RUIN_STATE_WIDTH);
}
