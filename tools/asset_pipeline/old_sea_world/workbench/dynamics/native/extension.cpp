#include <gdextension_interface.h>
#include "solver.h"
#include <cstring>

// One RefCounted per instance. No global mutable simulation registry.
// C ABI follows the project's existing GDExtension pattern.
namespace {
GDExtensionInterfaceGetProcAddress resolve;
GDExtensionClassLibraryPtr library;
template<class T>T symbol(const char *s){return reinterpret_cast<T>(resolve(s));}
using Name=uintptr_t;
Name type,base,op,empty,input;
constexpr auto array=GDEXTENSION_VARIANT_TYPE_PACKED_FLOAT32_ARRAY;
constexpr auto str=GDEXTENSION_VARIANT_TYPE_STRING_NAME;
GDExtensionInstanceBindingCallbacks binding{
    [](void*,void*)->void*{return nullptr;},
    [](void*,void*,void*){},
    [](void*,void*,GDExtensionBool)->GDExtensionBool{return 1;}
};
GDExtensionPtrBuiltInMethod length_of,resize;
GDExtensionTypeFromVariantConstructorFunc unpack;
GDExtensionVariantFromTypeConstructorFunc pack;
GDExtensionPtrConstructor make;
GDExtensionPtrDestructor drop;
GDExtensionInterfacePackedFloat32ArrayOperatorIndex writable;
GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst readable;
GDExtensionMethodBindPtr notify;

GDExtensionObjectPtr construct(void*,GDExtensionBool post){
    auto object=symbol<GDExtensionInterfaceClassdbConstructObject2>("classdb_construct_object2")(&base);
    auto *session=new drape::Session;
    symbol<GDExtensionInterfaceObjectSetInstance>("object_set_instance")(object,&type,session);
    symbol<GDExtensionInterfaceObjectSetInstanceBinding>("object_set_instance_binding")(object,&type,session,&binding);
    if(post){
        const int64_t what=0;
        const GDExtensionBool reverse=false;
        const void *args[]={&what,&reverse};
        symbol<GDExtensionInterfaceObjectMethodBindPtrcall>("object_method_bind_ptrcall")(notify,object,args,nullptr);
    }
    return object;
}
void release(void*,GDExtensionClassInstancePtr ptr){delete static_cast<drape::Session*>(ptr);}
void request(void*,GDExtensionClassInstancePtr ptr,const GDExtensionConstVariantPtr *args,
             GDExtensionInt argc,GDExtensionVariantPtr ret,GDExtensionCallError *err){
    if(argc!=1||symbol<GDExtensionInterfaceVariantGetType>("variant_get_type")(args[0])!=array){
        err->error=argc==1?GDEXTENSION_CALL_ERROR_INVALID_ARGUMENT:
            (argc<1?GDEXTENSION_CALL_ERROR_TOO_FEW_ARGUMENTS:GDEXTENSION_CALL_ERROR_TOO_MANY_ARGUMENTS);
        err->expected=argc==1?int(array):1;err->argument=0;
        symbol<GDExtensionInterfaceVariantNewNil>("variant_new_nil")(ret);
        return;
    }
    err->error=GDEXTENSION_CALL_OK;
    alignas(16) uint8_t data[32],output[32];
    unpack(data,const_cast<void*>(args[0]));make(output,nullptr);
    int64_t length=0;
    length_of(data,nullptr,&length,0);
    size_t used=0;
    const float *values=length>0&&ptr?
        static_cast<drape::Session*>(ptr)->request(readable(data,0),size_t(length),used):nullptr;
    if(values&&used){
        int64_t size=used,code=0;const void *parameters[]={&size};
        resize(output,parameters,&code,1);
        if(!code)std::memcpy(writable(output,0),values,used*sizeof(float));
    }
    pack(ret,output);drop(output);drop(data);
}
void initialize(void*,GDExtensionInitializationLevel level){
    if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    auto name=symbol<GDExtensionInterfaceStringNameNewWithUtf8Chars>("string_name_new_with_utf8_chars");
    name(&type,"TailoringDynamics");name(&base,"RefCounted");
    name(&op,"request");name(&empty,"");name(&input,"samples");
    Name length_id,size_id,object,note;
    name(&length_id,"size");name(&size_id,"resize");
    name(&object,"Object");name(&note,"notification");
    auto builtin=symbol<GDExtensionInterfaceVariantGetPtrBuiltinMethod>("variant_get_ptr_builtin_method");
    length_of=builtin(array,&length_id,3173160232LL);
    resize=builtin(array,&size_id,848867239);
    notify=symbol<GDExtensionInterfaceClassdbGetMethodBind>("classdb_get_method_bind")(&object,&note,4023243586LL);
    auto destructor=symbol<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor");
    for(auto id:{&length_id,&size_id,&object,&note})destructor(str)(id);
    drop=destructor(array);
    writable=symbol<GDExtensionInterfacePackedFloat32ArrayOperatorIndex>("packed_float32_array_operator_index");
    readable=symbol<GDExtensionInterfacePackedFloat32ArrayOperatorIndexConst>("packed_float32_array_operator_index_const");
    unpack=symbol<GDExtensionInterfaceGetVariantToTypeConstructor>("get_variant_to_type_constructor")(array);
    pack=symbol<GDExtensionInterfaceGetVariantFromTypeConstructor>("get_variant_from_type_constructor")(array);
    make=symbol<GDExtensionInterfaceVariantGetPtrConstructor>("variant_get_ptr_constructor")(array,0);
    GDExtensionClassCreationInfo4 cls{};
    cls.create_instance_func=construct;cls.free_instance_func=release;cls.is_exposed=1;
    symbol<GDExtensionInterfaceClassdbRegisterExtensionClass4>("classdb_register_extension_class4")(library,&type,&base,&cls);
    GDExtensionPropertyInfo ret{};
    ret.type=array;ret.name=&empty;ret.class_name=&empty;ret.hint_string=&empty;
    auto param=ret;param.name=&input;
    GDExtensionClassMethodArgumentMetadata meta{};
    GDExtensionClassMethodInfo method{};
    method.name=&op;method.call_func=request;method.method_flags=GDEXTENSION_METHOD_FLAG_NORMAL;
    method.has_return_value=1;method.return_value_info=&ret;method.argument_count=1;
    method.arguments_info=&param;method.arguments_metadata=&meta;
    symbol<GDExtensionInterfaceClassdbRegisterExtensionClassMethod>("classdb_register_extension_class_method")(library,&type,&method);
}
void terminate(void*,GDExtensionInitializationLevel level){
    if(level!=GDEXTENSION_INITIALIZATION_SCENE)return;
    symbol<GDExtensionInterfaceClassdbUnregisterExtensionClass>("classdb_unregister_extension_class")(library,&type);
    auto destructor=symbol<GDExtensionInterfaceVariantGetPtrDestructor>("variant_get_ptr_destructor")(str);
    for(auto name:{&type,&base,&op,&empty,&input})destructor(name);
}
}
extern "C" __attribute__((visibility("default"))) GDExtensionBool drape_init(
    GDExtensionInterfaceGetProcAddress proc,GDExtensionClassLibraryPtr lib,GDExtensionInitialization *init){
    resolve=proc;library=lib;
    init->initialize=initialize;init->deinitialize=terminate;
    init->minimum_initialization_level=GDEXTENSION_INITIALIZATION_SCENE;
    return 1;
}
