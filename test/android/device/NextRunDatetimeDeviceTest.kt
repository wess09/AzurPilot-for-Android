package com.azurpilot.ghio.device

import androidx.test.ext.junit.runners.AndroidJUnit4
import androidx.test.platform.app.InstrumentationRegistry
import org.junit.Assert.assertTrue
import org.junit.Test
import org.junit.runner.RunWith

/** Checks the date shortcut against the installed Runtime without running tasks. */
@RunWith(AndroidJUnit4::class)
class NextRunDatetimeDeviceTest {
    @Test fun runNowTimestampPassesRuntimeValidation() {
        val output = guestClient(InstrumentationRegistry.getInstrumentation().targetContext, """
            from datetime import datetime
            from module.api.config_service import ConfigService
            from module.api.protocol import ApiError
            service = ConfigService()
            paths = [f'{task}.Scheduler.NextRun' for task, groups in service.args.items()
                     if 'NextRun' in groups.get('Scheduler', {})]
            assert paths, 'No scheduled tasks found'
            for path in paths:
                try:
                    service.validate(path, '')
                except ApiError as exc:
                    assert 'YYYY-MM-DD HH:mm:ss' in str(exc), str(exc)
                else:
                    raise AssertionError(f'{path} accepted the broken empty value')
                assert service.validate(path, '2020-01-01 00:00:00') == path.split('.')
            assert datetime(2020, 1, 1) < datetime.now()
            print(f'NEXT_RUN_VALIDATED={len(paths)}')
        """.trimIndent())
        assertTrue(output, output.contains("NEXT_RUN_VALIDATED="))
    }
}
