-- 2-preserve-system-rotation.lua
-- Runs during KOReader's early patch phase (before FileManager/ReaderUI startup rotation).
-- Keeps MainActivity in SCREEN_ORIENTATION_FULL_USER (13) so Android system autorotation
-- governs all four orientations (0, 90, 180, 270) even when KOReader starts upside-down.

local ok_a, android = pcall(require, "android")
if not (ok_a and android) then
    return
end

android._brm_rotation_patch_loaded = true
local SCREEN_ORIENTATION_FULL_USER = 13

-- Directly invoke Activity.setRequestedOrientation(SCREEN_ORIENTATION_FULL_USER) via JNI.
-- We cannot delegate to android.orientation.set(13) because android-luajit-launcher rejects
-- any value > ASCREEN_ORIENTATION_FULL_SENSOR (10) with "ignoring invalid orientation".
local function setFullUserOrientationViaJNI(p_android)
    if not (p_android and p_android.app ~= nil and p_android.app.activity ~= nil
        and p_android.app.activity.vm ~= nil and p_android.app.activity.clazz ~= nil
        and p_android.jni and type(p_android.jni.context) == "function")
    then
        return false
    end
    local ok_ffi, ffi = pcall(require, "ffi")
    if not (ok_ffi and ffi) then
        return false
    end
    local applied = false
    pcall(p_android.jni.context, p_android.jni, p_android.app.activity.vm, function(jni)
        local env = jni and jni.env
        if env == nil or env[0] == nil then return end
        local clazz = p_android.app.activity.clazz
        if clazz == nil then return end
        local act_cls = (env[0].GetObjectClass and env[0].GetObjectClass(env, clazz))
            or env[0].FindClass(env, "android/app/Activity")
        if act_cls ~= nil then
            local mid = env[0].GetMethodID(env, act_cls, "setRequestedOrientation", "(I)V")
            if mid ~= nil then
                env[0].CallVoidMethod(env, clazz, mid, ffi.cast("jint", SCREEN_ORIENTATION_FULL_USER))
                if env[0].ExceptionCheck and env[0].ExceptionCheck(env) ~= 0 then
                    env[0].ExceptionClear(env)
                else
                    applied = true
                end
            elseif env[0].ExceptionCheck and env[0].ExceptionCheck(env) ~= 0 then
                env[0].ExceptionClear(env)
            end
            env[0].DeleteLocalRef(env, act_cls)
        elseif env[0].ExceptionCheck and env[0].ExceptionCheck(env) ~= 0 then
            env[0].ExceptionClear(env)
        end
    end)
    return applied
end

-- Real android-luajit-launcher orientation setter: android.orientation.set(new_orientation)
if type(android.orientation) == "table" and type(android.orientation.set) == "function"
    and not android.orientation._brm_full_user_patched
then
    android.orientation._brm_full_user_patched = true
    android.orientation._brm_orig_set = android.orientation.set
    android.orientation.set = function(_orientation)
        return setFullUserOrientationViaJNI(android)
    end
end

-- Defensive aliases (in case a launcher build or fork exposes these names)
if type(android.setScreenOrientation) == "function" and not android._brm_full_user_patched then
    android._brm_full_user_patched = true
    android._brm_orig_setScreenOrientation = android.setScreenOrientation
    android.setScreenOrientation = function(_orientation)
        return setFullUserOrientationViaJNI(android)
    end
end

if type(android.screen) == "table" and type(android.screen.setOrientation) == "function"
    and not android.screen._brm_full_user_patched
then
    android.screen._brm_full_user_patched = true
    android.screen._brm_orig_setOrientation = android.screen.setOrientation
    android.screen.setOrientation = function(_orientation)
        return setFullUserOrientationViaJNI(android)
    end
end

setFullUserOrientationViaJNI(android)
