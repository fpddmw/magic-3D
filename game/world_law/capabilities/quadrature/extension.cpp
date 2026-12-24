#include <gdextension_interface.h>
#include "material_cells.h"

// RefCounted owns two reusable buffers per lot. Pure spatial queries and
// offline snapshots retain the stateless entry point.
namespace {
GDExtensionInterfaceGetProcAddress get;
GDExtensionClassLibraryPtr library;
template<typename F> F proc(const char *s) { return reinterpret_cast<F>(get(s)); }
using Name = uintptr_t;
Name type, base, op, tx, joint, empty, state, request;
GDExtensionInstanceBindingCallbacks bindings{
    [](void*,void*) -> void* {return nullptr;},
    [](void*,void*,void*){},
    [](void*,void*,GDExtensionBool) -> GDExtensionBool {return 1;}
};
constexpr auto bytes = GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY;
GDExtensionPtrBuiltInMethod length_of, resize_bytes;
GDExtensionTypeFromVariantConstructorFunc unpack;
GDExtensionVariantFromTypeConstructorFunc pack;
GDExtensionPtrDestructor drop_bytes;
GDExtensionInterfacePackedByteArrayOperatorIndex writable;
GDExtensionInterfacePackedByteArrayOperatorIndexConst readable;

GDExtensionMethodBindPtr notification;
GDExtensionObjectPtr construct(void*,GDExtensionBool post){
    auto object=proc<GDExtensionInterfaceClassdbConstructObject2>("classdb_construct_object2")(&base);
    auto* owner=matter::create();
    proc<GDExtensionInterfaceObjectSetInstance>("object_set_instance")(object,&type,owner);
    proc<GDExtensionInterfaceObjectSetInstanceBinding>("object_set_instance_binding")(object,&type,owner,&bindings);
    if(post){
        const int64_t what=0;
        const GDExtensionBool reverse=false;
        const void *args[]={&what,&reverse};
        proc<GDExtensionInterfaceObjectMethodBindPtrcall>("object_method_bind_ptrcall")(notification,object,args,nullptr);
    }
    return object;
}
void release(void*,GDExtensionClassInstancePtr owner){
    matter::destroy(static_cast<matter::Resident*>(owner));
}
// An Array owns the RefCounted peers through this synchronous call.
// The engine resolves the private binding. No global registry, instance
// id in a save file or script-provided pointer can reach another lot.
matter::Bytes interact(matter::Resident* self,GDExtensionConstVariantPtr peers,const uint8_t* command,size_t bytes){
    auto indexed=proc<GDExtensionInterfaceVariantGetIndexed>("variant_get_indexed");
    auto destroy=proc<GDExtensionInterfaceVariantDestroy>("variant_destroy");
    auto get_id=proc<GDExtensionInterfaceVariantGetObjectInstanceId>("variant_get_object_instance_id");
    auto resolve=proc<GDExtensionInterfaceObjectGetInstanceFromId>("object_get_instance_from_id");
    auto binding=proc<GDExtensionInterfaceObjectGetInstanceBinding>("object_get_instance_binding");
    auto kind=proc<GDExtensionInterfaceVariantGetType>("variant_get_type");
    std::vector<matter::Resident*> owners{self};
    for(int i=0;i<=17;++i){
        alignas(16) uint8_t value[32];
        GDExtensionBool valid=0,absent=0;
        indexed(peers,i,value,&valid,&absent);
        GDObjectInstanceID id=valid&&kind(value)==GDEXTENSION_VARIANT_TYPE_OBJECT?get_id(value):0;
        destroy(value);
        if(absent)break;
        if(!id||i==17)return {};
        auto* object=resolve(id);
        if(!object)return {};
        auto* other=static_cast<matter::Resident*>(binding(object,&type,&bindings));
        if(!other)return {};
        owners.push_back(other);
    }
    return matter::together(owners,command,bytes);
}
void invoke(void* resident, GDExtensionClassInstancePtr owner, const GDExtensionConstVariantPtr *args,
            GDExtensionInt argc, GDExtensionVariantPtr result, GDExtensionCallError *err) {
    auto type_of = proc<GDExtensionInterfaceVariantGetType>("variant_get_type");
    err->error = GDEXTENSION_CALL_OK;
    const auto first=resident==&joint?GDEXTENSION_VARIANT_TYPE_ARRAY:bytes;
    if (argc != 2 || type_of(args[0]) != first || type_of(args[1]) != bytes) {
        err->error = argc < 2 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS :
            argc > 2 ? GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS : GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
        err->expected = argc == 2 ? int(type_of(args[0])==first?bytes:first) : 2;
        err->argument = argc == 2 && type_of(args[0]) == first ? 1 : 0;
        proc<GDExtensionInterfaceVariantNewNil>("variant_new_nil")(result);
        return;
    }
    alignas(16) uint8_t a[32], b[32], out[32];
    if(resident!=&joint)unpack(a, const_cast<void *>(args[0]));
    unpack(b, const_cast<void *>(args[1]));
    int64_t n = 0, k = 0;
    if(resident!=&joint)length_of(a, nullptr, &n, 0);
    length_of(b, nullptr, &k, 0);
    proc<GDExtensionInterfaceVariantGetPtrConstructor>("variant_get_ptr_constructor")(bytes,0)(out,nullptr);
    matter::Bytes data;
    try {
        if(k){
            auto arg=n?readable(a,0):nullptr;
            if(resident==&joint&&owner)data=interact(static_cast<matter::Resident*>(owner),args[0],readable(b,0),k);
            else if(resident&&owner)data=matter::transact(*static_cast<matter::Resident*>(owner),arg,n,readable(b,0),k);
            else if(!resident)data=matter::evaluate(arg,n,readable(b,0),k);
        }
    } catch (...) {
        data.clear();
    }
    if (!data.empty()) {
        int64_t sz = data.size(), error = 0;
        const void *sizes[] = {&sz};
        resize_bytes(out,sizes,&error,1);
        if (!error) std::copy(data.begin(),data.end(),writable(out,0));
    }
    pack(result,out);
    drop_bytes(out);
    if(resident!=&joint)drop_bytes(a);
    drop_bytes(b);
}
void initialize(void*,GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    auto name = proc<GDExtensionInterfaceStringNameNewWithUtf8Chars>("string_name_new_with_utf8_chars");
    name(&type,"MaterialQuadrature");
    name(&base,"RefCounted");
    name(&joint,"together");
    name(&tx,"transact");
    name(&op,"evaluate");
    name(&empty,"");
    name(&state,"samples");
    name(&request,"step");
    Name size_id, resize_id;
    name(&size_id,"size");
    name(&resize_id,"resize");
    auto method = proc<GDExtensionInterfaceVariantGetPtrBuiltinMethod>("variant_get_ptr_builtin_method");
    length_of = method(bytes,&size_id,3173160232LL);
    resize_bytes = method(bytes,&resize_id,848867239);
    auto destructor = proc<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor");
    destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&size_id);
    destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&resize_id);
    drop_bytes = destructor(bytes);
    writable = proc<GDExtensionInterfacePackedByteArrayOperatorIndex>("packed_byte_array_operator_index");
    readable = proc<GDExtensionInterfacePackedByteArrayOperatorIndexConst>("packed_byte_array_operator_index_const");
    unpack = proc<GDExtensionInterfaceGetVariantToTypeConstructor>("get_variant_to_type_constructor")(bytes);
    pack = proc<GDExtensionInterfaceGetVariantFromTypeConstructor>("get_variant_from_type_constructor")(bytes);
    GDExtensionClassCreationInfo4 cls{};
    Name object,note;
    name(&object,"Object");
    name(&note,"notification");
    notification=proc<GDExtensionInterfaceClassdbGetMethodBind>("classdb_get_method_bind")(&object,&note,4023243586LL);
    destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&object);
    destructor(GDEXTENSION_VARIANT_TYPE_STRING_NAME)(&note);
    cls.create_instance_func=construct;
    cls.free_instance_func=release;
    cls.is_exposed = 1;
    proc<GDExtensionInterfaceClassdbRegisterExtensionClass4>("classdb_register_extension_class4")(library,&type,&base,&cls);
    Name hint = 0;
    GDExtensionPropertyInfo ret{};
    ret.type = bytes;
    ret.name = &empty;
    ret.class_name = &empty;
    ret.hint_string = &hint;
    GDExtensionPropertyInfo params[] = {ret,ret};
    params[0].name = &state;
    params[1].name = &request;
    GDExtensionClassMethodArgumentMetadata metadata[2]{};
    GDExtensionClassMethodInfo m{};
    m.name = &op;
    m.call_func = invoke;
    m.method_flags = GDEXTENSION_METHOD_FLAG_STATIC;
    m.has_return_value = 1;
    m.return_value_info = &ret;
    m.argument_count = 2;
    m.arguments_info = params;
    m.arguments_metadata = metadata;
    proc<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(library,&type,&m);
    m.name=&tx;
    m.method_userdata=&tx;
    m.method_flags=GDEXTENSION_METHOD_FLAG_NORMAL;
    proc<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(library,&type,&m);
    m.name=&joint;
    m.method_userdata=&joint;
    params[0].type=GDEXTENSION_VARIANT_TYPE_ARRAY;
    proc<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(library,&type,&m);
}
void finish(void*, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    proc<GDExtensionInterfaceClassdbUnregisterExtensionClass>("classdb_unregister_extension_class")(library,&type);
    auto drop = proc<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor")(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    for (auto p : {&type,&base,&op,&tx,&joint,&empty,&state,&request}) drop(p);
}
}
extern "C" GDExtensionBool __attribute__((visibility("default"))) material_cells_init(GDExtensionInterfaceGetProcAddress get_proc,
        GDExtensionClassLibraryPtr lib,GDExtensionInitialization *init) {
    get = get_proc;
    library = lib;
    init->initialize = initialize;
    init->deinitialize = finish;
    init->minimum_initialization_level = GDEXTENSION_INITIALIZATION_SCENE;
    return 1;
}
