package com.azurpilot.ghio.domain

/** 特权执行后端，不包含宿主策略。 / Privileged execution backend without host policy. */
enum class RemoteBackend(val display: String) { SHIZUKU("Shizuku / ADB"), ROOT("Root") }
