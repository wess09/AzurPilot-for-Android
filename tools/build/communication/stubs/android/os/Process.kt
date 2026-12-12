package android.os

/** JVM contract-test binding only. Tests must never kill operating-system processes. */
object Process {
    fun myPid(): Int = ProcessHandle.current().pid().toInt()
    fun killProcess(pid: Int): Nothing = error("Process termination is unavailable in JVM tests: $pid")
}
