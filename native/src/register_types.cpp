#include "register_types.hpp"
#include "crowd_system.hpp"
#include "map/map_generator.hpp"
#include "corpse/corpse_system.hpp"
#include "ruin/ruin_system.hpp"
#include "unit_lod_system.hpp"

#include <gdextension_interface.h>
#include <godot_cpp/godot.hpp>

void initializeZunionModule(godot::ModuleInitializationLevel level)
{
    if (level != godot::MODULE_INITIALIZATION_LEVEL_SCENE)
    {
        return;
    }

    // 새 클래스는 여기에 등록한다.
    GDREGISTER_CLASS(UnitLodSystem);
    GDREGISTER_CLASS(CrowdSystem);
    GDREGISTER_CLASS(MapGenerator);
    GDREGISTER_CLASS(RuinSystem);
    GDREGISTER_CLASS(CorpseSystem);
}

void uninitializeZunionModule(godot::ModuleInitializationLevel)
{
}

extern "C" GDExtensionBool GDE_EXPORT zunion_library_init(
    GDExtensionInterfaceGetProcAddress getProcAddress,
    GDExtensionClassLibraryPtr library,
    GDExtensionInitialization* initialization)
{
    godot::GDExtensionBinding::InitObject init(getProcAddress, library, initialization);
    init.register_initializer(initializeZunionModule);
    init.register_terminator(uninitializeZunionModule);
    init.set_minimum_library_initialization_level(godot::MODULE_INITIALIZATION_LEVEL_SCENE);
    return init.init();
}
