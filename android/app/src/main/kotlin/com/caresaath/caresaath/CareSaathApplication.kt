package com.caresaath.caresaath

import android.app.Application

/** Ensures the loud call channel exists before any FCM/background isolate runs. */
class CareSaathApplication : Application() {
    override fun onCreate() {
        super.onCreate()
        PushChannels.create(this)
    }
}
