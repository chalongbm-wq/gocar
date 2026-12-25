package com.gocar.app

import com.ryanheise.audioservice.AudioServiceActivity

/**
 * Extends [AudioServiceActivity] so the phone UI and Android Auto's background
 * MediaBrowserService share the exact same FlutterEngine instance.
 */
class MainActivity : AudioServiceActivity()
