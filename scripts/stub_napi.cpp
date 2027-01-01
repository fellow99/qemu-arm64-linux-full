#include <string.h>
#include <stdlib.h>
#include "napi/native_api.h"
#include "napi/native_node_api.h"

#ifndef STUB_MODULE
#define STUB_MODULE "multimedia.audio"
#endif

static napi_value Undef(napi_env env) {
    napi_value u; napi_get_undefined(env, &u); return u;
}

static napi_value MakeObj(napi_env env);

static napi_value GenericFn(napi_env env, napi_callback_info info) {
    size_t argc = 8;
    napi_value argv[8];
    napi_value thisv = nullptr;
    void* data = nullptr;
    napi_get_cb_info(env, info, &argc, argv, &thisv, &data);
    const char* nm = data ? (const char*)data : "";
    if (strcmp(nm, "getVolumeManager") == 0 || strcmp(nm, "getStreamManager") == 0 ||
        strcmp(nm, "getRoutingManager") == 0 || strcmp(nm, "getSpatializationManager") == 0 ||
        strcmp(nm, "getEffectManager") == 0 || strcmp(nm, "getSessionManager") == 0 ||
        strcmp(nm, "createAudioRenderer") == 0 || strcmp(nm, "createAudioCapturer") == 0 ||
        strcmp(nm, "createTonePlayer") == 0 || strcmp(nm, "createAudioPlayer") == 0 ||
        strcmp(nm, "createAVPlayer") == 0 || strcmp(nm, "createAVRecorder") == 0 ||
        strcmp(nm, "createAVScreenCaptureRecorder") == 0 || strncmp(nm, "create", 6) == 0) {
        return MakeObj(env);
    }
    if (strcmp(nm, "getPixelMap") == 0 || strcmp(nm, "getImage") == 0) {
        napi_value cb = nullptr;
        for (size_t i = 0; i < argc; i++) {
            napi_valuetype t; napi_typeof(env, argv[i], &t);
            if (t == napi_function) cb = argv[i];
        }
        if (cb != nullptr) {
            napi_value a2[2];
            napi_get_null(env, &a2[0]);
            napi_get_null(env, &a2[1]);
            napi_value r;
            napi_call_function(env, Undef(env), cb, 2, a2, &r);
            return Undef(env);
        }
        napi_deferred def; napi_value p;
        napi_create_promise(env, &def, &p);
        napi_value nul; napi_get_null(env, &nul);
        napi_resolve_deferred(env, def, nul);
        return p;
    }
    if (strcmp(nm, "getVolumeGroupManager") == 0 || strcmp(nm, "getVolumeGroupInfos") == 0 ||
        strncmp(nm, "get", 3) == 0) {
        napi_value cb = nullptr;
        for (size_t i = 0; i < argc; i++) {
            napi_valuetype t; napi_typeof(env, argv[i], &t);
            if (t == napi_function) cb = argv[i];
        }
        if (cb != nullptr) {
            napi_value a2[2];
            napi_get_null(env, &a2[0]);
            if (strcmp(nm, "getRingerMode") == 0) {
                napi_create_int32(env, 2, &a2[1]);
            } else if (strncmp(nm, "is", 2) == 0 || strncmp(nm, "has", 3) == 0) {
                napi_get_boolean(env, false, &a2[1]);
            } else {
                napi_create_int32(env, 0, &a2[1]);
            }
            napi_value r;
            napi_call_function(env, Undef(env), cb, 2, a2, &r);
            return Undef(env);
        }
        napi_deferred def; napi_value p;
        napi_create_promise(env, &def, &p);
        napi_value res;
        if (strstr(nm, "Infos") != nullptr || strstr(nm, "Devices") != nullptr) {
            napi_create_array(env, &res);
        } else if (strstr(nm, "VolumeGroupManager") != nullptr || strstr(nm, "Manager") != nullptr) {
            res = MakeObj(env);
        } else {
            napi_create_int32(env, 0, &res);
        }
        napi_resolve_deferred(env, def, res);
        return p;
    }
    if (strcmp(nm, "on") == 0 || strcmp(nm, "off") == 0 || strcmp(nm, "register") == 0 ||
        strcmp(nm, "unregister") == 0 || strcmp(nm, "start") == 0 || strcmp(nm, "stop") == 0 ||
        strcmp(nm, "prepare") == 0 || strcmp(nm, "play") == 0 || strcmp(nm, "pause") == 0 ||
        strcmp(nm, "release") == 0 || strcmp(nm, "reset") == 0 || strcmp(nm, "seek") == 0 ||
        strcmp(nm, "restore") == 0) {
        return Undef(env);
    }
    napi_value cb = nullptr;
    for (size_t i = 0; i < argc; i++) {
        napi_valuetype t; napi_typeof(env, argv[i], &t);
        if (t == napi_function) cb = argv[i];
    }
    if (cb != nullptr) {
        napi_value a2[2];
        napi_get_null(env, &a2[0]);
        if (strcmp(nm, "getRingerMode") == 0) {
            napi_create_int32(env, 2, &a2[1]);
        } else if (strncmp(nm, "is", 2) == 0 || strncmp(nm, "has", 3) == 0) {
            napi_get_boolean(env, false, &a2[1]);
        } else {
            napi_create_int32(env, 0, &a2[1]);
        }
        napi_value r;
        napi_call_function(env, Undef(env), cb, 2, a2, &r);
    }
    return Undef(env);
}

static napi_value MakeObj(napi_env env) {
    napi_value obj; napi_create_object(env, &obj);
    static const char* names[] = {
        "on", "off", "register", "unregister",
        "getVolumeManager", "getStreamManager", "getRoutingManager", "getSpatializationManager",
        "getEffectManager", "getSessionManager", "getVolumeGroupManager", "getVolumeGroupInfos",
        "getMaxVolume", "getMinVolume", "getVolume", "getVolumeLevel",
        "setVolume", "setVolumeLevel", "setRingerMode", "setRingerModeCallback",
        "isMute", "mute", "isActive", "activateVolumeType", "deactivateVolumeType",
        "getRingerMode", "getActiveVolumeType", "getSystemVolumeType", "getStreamUsage",
        "getAudioScene", "getAudioRendererInfo", "getFocusStatus", "requestFocus", "abandonFocus",
        "getDevices", "getPreferredOutputDeviceForRendererInfo", "setPreferredOutputDeviceForRendererInfo",
        "setDefaultOutputDevice", "setVolumeType", "getSignalInformation", "getSignalInformationList",
        "getPixelMap", "getImage", "getWallpaperId", "getWallpaperMinHeight", "getWallpaperMinWidth",
        "setWallpaper", "setImage", "getColors", "getFileUri", "isChangeAllowed", "isUserChangeAllowed",
        "getWallpaperType", "setWallpaperType", "getWallpaperInfo", "restore",
        "getNetworkState", "getNetworkStateList", "getSlotId", "getSimState", "getSimStateList",
        "getDefaultVoiceSlotId", "getOpKey", "getOpName", "getOperatorName", "getIsoCountryCode",
        "getCardType", "getSimIccId", "getSimTelephoneNumber", "getAbnormalTypes",
        "getActiveSimIds", "getActiveSimId", "getMaxSignalStrength", "getRadioTech",
        "getNetworkSearchInformation", "getPreferredNetworkMode", "getPreferredNetworkModeList",
        "hasSimCard", "hasOperatorPrivileges", "createAudioRenderer", "createAudioCapturer", "createTonePlayer",
        "createAudioPlayer", "createAVPlayer", "createAVRecorder", "createAVScreenCaptureRecorder",
        "prepare", "play", "pause", "stop", "release", "reset", "seek",
        nullptr
    };
    for (int i = 0; names[i] != nullptr; i++) {
        napi_value fn;
        napi_create_function(env, names[i], NAPI_AUTO_LENGTH, GenericFn, (void*)names[i], &fn);
        napi_set_named_property(env, obj, names[i], fn);
    }
    return obj;
}

static napi_value AudioManagerFn(napi_env env, napi_callback_info info) {
    return MakeObj(env);
}

static napi_value Init(napi_env env, napi_value exports) {
    static const char* names[] = {
        "on", "off", "register", "unregister",
        "getVolumeManager", "getStreamManager", "getRoutingManager", "getSpatializationManager",
        "getEffectManager", "getSessionManager", "getVolumeGroupManager", "getVolumeGroupInfos",
        "getMaxVolume", "getMinVolume", "getVolume", "getVolumeLevel",
        "setVolume", "setVolumeLevel", "setRingerMode", "setRingerModeCallback",
        "isMute", "mute", "isActive", "activateVolumeType", "deactivateVolumeType",
        "getRingerMode", "getActiveVolumeType", "getSystemVolumeType", "getStreamUsage",
        "getAudioScene", "getAudioRendererInfo", "getFocusStatus", "requestFocus", "abandonFocus",
        "getDevices", "getPreferredOutputDeviceForRendererInfo", "setPreferredOutputDeviceForRendererInfo",
        "setDefaultOutputDevice", "setVolumeType", "getSignalInformation", "getSignalInformationList",
        "getPixelMap", "getImage", "getWallpaperId", "getWallpaperMinHeight", "getWallpaperMinWidth",
        "setWallpaper", "setImage", "getColors", "getFileUri", "isChangeAllowed", "isUserChangeAllowed",
        "getWallpaperType", "setWallpaperType", "getWallpaperInfo", "restore",
        "getNetworkState", "getNetworkStateList", "getSlotId", "getSimState", "getSimStateList",
        "getDefaultVoiceSlotId", "getOpKey", "getOpName", "getOperatorName", "getIsoCountryCode",
        "getCardType", "getSimIccId", "getSimTelephoneNumber", "getAbnormalTypes",
        "getActiveSimIds", "getActiveSimId", "getMaxSignalStrength", "getRadioTech",
        "getNetworkSearchInformation", "getPreferredNetworkMode", "getPreferredNetworkModeList",
        "hasSimCard", "hasOperatorPrivileges", "createAudioRenderer", "createAudioCapturer", "createTonePlayer",
        "createAudioPlayer", "createAVPlayer", "createAVRecorder", "createAVScreenCaptureRecorder",
        "prepare", "play", "pause", "stop", "release", "reset", "seek",
        nullptr
    };
    for (int i = 0; names[i] != nullptr; i++) {
        napi_value fn;
        napi_create_function(env, names[i], NAPI_AUTO_LENGTH, GenericFn, (void*)names[i], &fn);
        napi_set_named_property(env, exports, names[i], fn);
    }
    napi_value fn;
    napi_create_function(env, "getAudioManager", NAPI_AUTO_LENGTH, AudioManagerFn, nullptr, &fn);
    napi_set_named_property(env, exports, "getAudioManager", fn);

    napi_value ev; napi_create_object(env, &ev);
    static const char* volKeys[] = {"VOICE_CALL","RINGTONE","MEDIA","ALARM","NOTIFICATION",
        "VOICE_ASSISTANT","ACCESSIBILITY","ULTRASONIC","SYSTEM","ALL",nullptr};
    for (int i=0; volKeys[i]; i++) {
        napi_value v; napi_create_int32(env, i, &v);
        napi_set_named_property(env, ev, volKeys[i], v);
    }
    napi_set_named_property(env, exports, "AudioVolumeType", ev);
    napi_value z; napi_create_int32(env, 0, &z);
    napi_set_named_property(env, exports, "DEFAULT_VOLUME_GROUP_ID", z);
    napi_value rm; napi_create_object(env, &rm);
    napi_set_named_property(env, rm, "RINGER_MODE_SILENT", z);
    napi_value one; napi_create_int32(env, 1, &one);
    napi_set_named_property(env, rm, "RINGER_MODE_VIBRATE", one);
    napi_value two; napi_create_int32(env, 2, &two);
    napi_set_named_property(env, rm, "RINGER_MODE_NORMAL", two);
    napi_set_named_property(env, exports, "AudioRingerMode", rm);
    napi_value wt; napi_create_object(env, &wt);
    napi_set_named_property(env, wt, "WALLPAPER_SYSTEM", z);
    napi_set_named_property(env, wt, "WALLPAPER_LOCKSCREEN", one);
    napi_set_named_property(env, wt, "WALLPAPER_SYSTEM_LOCKSCREEN", two);
    napi_set_named_property(env, exports, "WallpaperType", wt);
    return exports;
}

static napi_module g_module = {
    1, 0, nullptr, Init, STUB_MODULE, nullptr
};
extern "C" __attribute__((constructor)) void StubRegister() {
    napi_module_register(&g_module);
}
