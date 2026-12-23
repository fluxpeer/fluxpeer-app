// SPDX-License-Identifier: AGPL-3.0-or-later
package dev.fluxpeer.fluxpeer

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings

/**
 * Direct / sideload distribution flavor: allowed to request direct
 * battery-optimization exemption for aggressive OEM ROMs.
 */
object BatteryExemptionHelper {
    const val isPlayStoreBuild: Boolean = false
    const val supportsDirectBatteryExemption: Boolean = true

    @Suppress("BatteryLife")
    fun requestBatteryExemption(ctx: Context) {
        runCatching {
            ctx.startActivity(
                Intent(Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS, Uri.parse("package:${ctx.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }.onFailure { openBatterySettings(ctx) }
    }

    private fun openBatterySettings(ctx: Context) {
        runCatching {
            ctx.startActivity(
                Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS)
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
