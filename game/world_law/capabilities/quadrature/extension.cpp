#include <gdextension_interface.h>
#include "material_cells.h"

// One static method. GDScript owns both the authoritative buffer and the
// lifetime of every snapshot. No native singletons holding live matter.
namespace {
GDExtensionInterfaceGetProcAddress get;
GDExtensionClassLibraryPtr library;
template<typename F> F proc(const char *s) { return reinterpret_cast<F>(get(s)); }
using Name = uintptr_t;
Name type, base, op, empty, state, request;
constexpr auto bytes = GDEXTENSION_VARIANT_TYPE_PACKED_BYTE_ARRAY;
GDExtensionPtrBuiltInMethod length_of, resize_bytes;
GDExtensionTypeFromVariantConstructorFunc unpack;
GDExtensionVariantFromTypeConstructorFunc pack;
GDExtensionPtrDestructor drop_bytes;
GDExtensionInterfacePackedByteArrayOperatorIndex writable;
GDExtensionInterfacePackedByteArrayOperatorIndexConst readable;

void invoke(void*, GDExtensionClassInstancePtr, const GDExtensionConstVariantPtr *args,
            GDExtensionInt argc, GDExtensionVariantPtr result, GDExtensionCallError *err) {
    auto type_of = proc<GDExtensionInterfaceVariantGetType>("variant_get_type");
    err->error = GDEXTENSION_CALL_OK;
    if (argc != 2 || type_of(args[0]) != bytes || type_of(args[1]) != bytes) {
        err->error = argc < 2 ? GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS :
            argc > 2 ? GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS : GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT;
        err->expected = argc == 2 ? int(bytes) : 2;
        err->argument = argc == 2 && type_of(args[0]) == bytes ? 1 : 0;
        proc<GDExtensionInterfaceVariantNewNil>("variant_new_nil")(result);
        return;
    }
    alignas(16) uint8_t a[32], b[32], out[32];
    unpack(a, const_cast<void *>(args[0]));
    unpack(b, const_cast<void *>(args[1]));
    int64_t n = 0, k = 0;
    length_of(a, nullptr, &n, 0);
    length_of(b, nullptr, &k, 0);
    proc<GDExtensionInterfaceVariantGetPtrConstructor>("variant_get_ptr_constructor")(bytes,0)(out,nullptr);
    matter::Bytes data;
    try {
        if (k) data = matter::evaluate(n ? readable(a,0) : nullptr,n,readable(b,0),k);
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
    drop_bytes(a);
    drop_bytes(b);
}
void initialize(void*,GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    auto name = proc<GDExtensionInterfaceStringNameNewWithUtf8Chars>("string_name_new_with_utf8_chars");
    name(&type,"MaterialQuadrature");
    name(&base,"Object");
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
    cls.is_abstract = 1;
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
}
void finish(void*, GDExtensionInitializationLevel level) {
    if (level != GDEXTENSION_INITIALIZATION_SCENE) return;
    proc<GDExtensionInterfaceClassdbUnregisterExtensionClass>("classdb_unregister_extension_class")(library,&type);
    auto drop = proc<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor")(GDEXTENSION_VARIANT_TYPE_STRING_NAME);
    for (auto p : {&type,&base,&op,&empty,&state,&request}) drop(p);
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
