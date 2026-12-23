// SPDX-License-Identifier: AGPL-3.0-or-later
package dev.fluxpeer.fluxpeer

import android.content.Context
import android.content.Intent
import android.net.Uri
import android.provider.Settings

/**
 * Google Play distribution flavor: omits direct battery-exemption permission
 * and directs users to standard system app settings instead.
 */
object BatteryExemptionHelper {
    const val isPlayStoreBuild: Boolean = true
    const val supportsDirectBatteryExemption: Boolean = false

    fun requestBatteryExemption(ctx: Context) {
        runCatching {
            ctx.startActivity(
                Intent(Settings.ACTION_APPLICATION_DETAILS_SETTINGS, Uri.parse("package:${ctx.packageName}"))
                    .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
            )
        }
    }
}
