// SPDX-License-Identifier: AGPL-3.0-or-later
package dev.fluxpeer.fluxpeer

import android.content.Intent
import android.os.ParcelFileDescriptor
import org.json.JSONObject
import org.junit.Assert.*
import org.junit.Test
import org.junit.runner.RunWith
import org.robolectric.Robolectric
import org.robolectric.RobolectricTestRunner
import org.robolectric.Shadows.shadowOf
import org.robolectric.annotation.Config
import java.util.concurrent.CopyOnWriteArrayList
import java.util.concurrent.CountDownLatch
import java.util.concurrent.TimeUnit

@RunWith(RobolectricTestRunner::class)
@Config(sdk = [28], manifest = Config.NONE)
class VpnServiceTest {
    private val workManager = org.mockito.Mockito.mock(androidx.work.impl.WorkManagerImpl::class.java)
    @org.junit.Before fun initWorkManager() {
        androidx.work.impl.WorkManagerImpl.setDelegate(workManager)
        org.mockito.Mockito.`when`(workManager.cancelUniqueWork("fluxpeer-watchdog"))
            .thenReturn(androidx.work.impl.OperationImpl().also { it.markState(androidx.work.Operation.SUCCESS) })
    }
    @org.junit.After fun resetWorkManager() { androidx.work.impl.WorkManagerImpl.setDelegate(null) }
    class Engine : NodeBackend {
        var fd: ParcelFileDescriptor? = null
        val generations = CopyOnWriteArrayList<Long>()
        var stops = 0
        var failStop = false
        var beforeStop: () -> Unit = {}
        override fun bind(service: FluxpeerVpnService?) {}
        override fun run(config: String, fd: Int, generation: Long): String {
            this.fd = ParcelFileDescriptor.adoptFd(fd)
            generations.add(generation)
            return "{\"ok\":true}"
        }
        override fun stop() {
            beforeStop()
            check(!failStop) { "Injected native stop failure" }
            stops++; fd?.close(); fd = null
        }
    }
    private fun routes() = JSONObject("""{"address_v4":"100.72.16.1","overlay_cidrs":["100.72.16.0/24"],"dns":[],"mtu":1380,"subnets":[]}""")
    private fun record() = JSONObject("""{"networkId":"net-1","deviceId":"dev-1","controlUrl":"https://a.example","overlayV4":"100.72.16.1","client_prikey":"private","auth_token":"token"}""")
    private fun drain() { FluxpeerVpnService.drain().get(3, TimeUnit.SECONDS); shadowOf(android.os.Looper.getMainLooper()).idle() }
    private fun setup(service: FluxpeerVpnService, engine: Engine, peers: MutableList<ParcelFileDescriptor>, wait: Boolean = true): String {
        service.engine = engine
        service.scheduleWatchdog = {}
        service.establish = { val pipe = ParcelFileDescriptor.createPipe(); peers.add(pipe[1]); pipe[0] }
        val record = record(); val key = Membership.key(record)
        FluxpeerBridge.saveNetwork(service, key, record)
        FluxpeerBridge.saveEngineConfig(service, key, record, routes())
        service.onStartCommand(Intent().setAction(FluxpeerVpnService.ACTION_START).putExtra(FluxpeerVpnService.EXTRA_NETWORK_ID, key), 0, 1)
        if (!wait) return key
        drain()
        assertFalse(org.robolectric.shadows.ShadowLog.getLogs().joinToString("\n") { "${it.msg}: ${it.throwable?.stackTraceToString()}" }, engine.generations.isEmpty())
        return key
    }
    @Test fun routesRequireReadyAndRebuildRejectsPreviousGenerationCallbacks() {
        val controller = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val service = controller.get(); val engine = Engine(); val peers = mutableListOf<ParcelFileDescriptor>()
        try {
            setup(service, engine, peers)
            val first = engine.generations.single()
            assertEquals("connecting", FluxpeerBridge.snapshot["state"])
            service.onRoutes(first, routes().toString()); drain()
            assertEquals(1, engine.generations.size) // cached first report does not rebuild
            assertEquals("connecting", FluxpeerBridge.snapshot["state"])
            service.onReady(first); drain()
            assertEquals("connected", FluxpeerBridge.snapshot["state"])
            val changed = routes().put("subnets", org.json.JSONArray(listOf("192.0.2.0/24")))
            service.onRoutes(first, changed.toString()); drain()
            val second = engine.generations.last()
            assertNotEquals(first, second); assertEquals(2, engine.generations.size)
            assertEquals("connecting", FluxpeerBridge.snapshot["state"])
            service.onReady(first); service.onEngineExit(first); drain()
            assertEquals("connecting", FluxpeerBridge.snapshot["state"]); assertNotNull(engine.fd)
            service.onRoutes(second, changed.toString()); service.onReady(second); drain()
            assertEquals("connected", FluxpeerBridge.snapshot["state"])
            service.onEngineExit(second); drain(); drain()
            assertEquals("error", FluxpeerBridge.snapshot["state"]); assertNull(engine.fd)
        } finally { controller.destroy(); drain(); peers.forEach { it.close() } }
    }
    @Test fun destroyedOldServiceCannotStopReplacementOrOverwriteItsStatus() {
        val old = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val next = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val peers = mutableListOf<ParcelFileDescriptor>(); val first = Engine(); val second = Engine()
        try {
            setup(old.get(), first, peers)
            setup(next.get(), second, peers)
            val generation = second.generations.last()
            next.get().onRoutes(generation, routes().toString()); next.get().onReady(generation); drain()
            old.destroy(); drain()
            assertNotNull(second.fd); assertEquals(0, second.stops)
            assertEquals("connected", FluxpeerBridge.snapshot["state"])
        } finally { next.destroy(); drain(); peers.forEach { it.close() } }
    }
    @Test fun delayedDestroyedServiceCleanupFinishesBeforeReplacementAcquiresEngine() {
        val old = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val next = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val peers = mutableListOf<ParcelFileDescriptor>(); val first = Engine(); val second = Engine()
        val entered = CountDownLatch(1); val release = CountDownLatch(1)
        try {
            setup(old.get(), first, peers)
            first.beforeStop = { entered.countDown(); check(release.await(3, TimeUnit.SECONDS)) }
            old.destroy()
            assertTrue(entered.await(3, TimeUnit.SECONDS))
            setup(next.get(), second, peers, wait = false)
            assertTrue(second.generations.isEmpty())
            release.countDown(); drain()
            val generation = second.generations.single()
            next.get().onRoutes(generation, routes().toString()); next.get().onReady(generation); drain()
            assertNull(first.fd); assertEquals(1, first.stops)
            assertNotNull(second.fd); assertEquals(0, second.stops)
            assertEquals("connected", FluxpeerBridge.snapshot["state"])
        } finally { release.countDown(); next.destroy(); drain(); peers.forEach { it.close() } }
    }
    @Test fun leavingAnotherControllerDoesNotStopActiveMemberOrClearItsReconnectMarker() {
        val controller = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val service = controller.get(); val engine = Engine(); val peers = mutableListOf<ParcelFileDescriptor>()
        try {
            val active = setup(service, engine, peers)
            val other = record().put("controlUrl", "https://b.example"); val key = Membership.key(other)
            FluxpeerBridge.saveNetwork(service, key, other)
            val done = CountDownLatch(1); var error: Exception? = null
            FluxpeerVpnService.leave(service, key) { error = it; done.countDown() }
            assertTrue(done.await(3, TimeUnit.SECONDS)); assertNull(error)
            assertNotNull(engine.fd); assertEquals(0, engine.stops)
            assertEquals(active, FluxpeerBridge.loadLastActive(service))
            assertNotNull(FluxpeerBridge.loadNetwork(service, active)); assertNull(FluxpeerBridge.loadNetwork(service, key))
            org.mockito.Mockito.verifyNoInteractions(workManager)
        } finally { controller.destroy(); drain(); peers.forEach { it.close() } }
    }
    @Test fun failedWatchdogCancellationRetainsMembershipAndReportsFailure() {
        val controller = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val service = controller.get(); val engine = Engine(); val peers = mutableListOf<ParcelFileDescriptor>()
        try {
            val key = setup(service, engine, peers)
            org.mockito.Mockito.`when`(workManager.cancelUniqueWork("fluxpeer-watchdog"))
                .thenReturn(androidx.work.impl.OperationImpl().also { it.markState(androidx.work.Operation.State.FAILURE(java.io.IOException("cancel failed"))) })
            val done = CountDownLatch(1); var error: Exception? = null
            FluxpeerVpnService.leave(service, key) { error = it; done.countDown() }
            assertTrue(done.await(3, TimeUnit.SECONDS)); assertNotNull(error)
            assertNull(engine.fd); assertNotNull(FluxpeerBridge.loadNetwork(service, key))
            assertEquals(key, FluxpeerBridge.loadLastActive(service))
        } finally { controller.destroy(); drain(); peers.forEach { it.close() } }
    }
    @Test fun leaveWaitsForStopAndRetainsCredentialsOnCleanupFailure() {
        val controller = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val service = controller.get(); val engine = Engine(); val peers = mutableListOf<ParcelFileDescriptor>()
        try {
            val key = setup(service, engine, peers)
            engine.failStop = true
            val failed = CountDownLatch(1); var error: Exception? = null
            FluxpeerVpnService.leave(service, key) { error = it; failed.countDown() }
            assertTrue(failed.await(3, TimeUnit.SECONDS)); assertNotNull(error)
            assertNotNull(FluxpeerBridge.loadNetwork(service, key)); assertNotNull(engine.fd)
            engine.failStop = false
            assertEquals(key, FluxpeerBridge.loadLastActive(service))
            val done = CountDownLatch(1)
            FluxpeerVpnService.leave(service, key) { error = it; done.countDown() }
            assertTrue(done.await(3, TimeUnit.SECONDS)); assertNull(error)
            assertNull(engine.fd); assertNull(FluxpeerBridge.loadNetwork(service, key))
            assertNull(FluxpeerBridge.loadLastActive(service))
            org.mockito.Mockito.verify(workManager).cancelUniqueWork("fluxpeer-watchdog")
            assertNull(FluxpeerBridge.loadEngineConfig(service, key, record()))
        } finally { engine.failStop = false; controller.destroy(); drain(); peers.forEach { it.close() } }
    }

    @Test fun liveStatsIncrementAndRejectStaleGenerations() {
        val controller = Robolectric.buildService(FluxpeerVpnService::class.java).create()
        val service = controller.get(); val engine = Engine(); val peers = mutableListOf<ParcelFileDescriptor>()
        try {
            setup(service, engine, peers)
            val first = engine.generations.single()
            service.onRoutes(first, routes().toString())
            service.onReady(first); drain()
            val initialConnectedAt = FluxpeerBridge.snapshot["connectedAtMs"] as Long
            assertTrue(initialConnectedAt > 0L)

            val stats1 = """{"peers":[{"name":"office-mac","pubkey":"${"a".repeat(64)}","endpoint":"203.0.113.10:51820","transport":"udp-direct","lastHandshakeMs":1700000123000,"rxBytes":1024,"txBytes":2048,"rttMs":7}]}"""
            service.onStats(first, stats1); drain()
            @Suppress("UNCHECKED_CAST")
            val snapPeers1 = FluxpeerBridge.snapshot["peers"] as List<Map<String, Any?>>
            assertEquals(1, snapPeers1.size)
            assertEquals("office-mac", snapPeers1[0]["name"])
            assertEquals("203.0.113.10:51820", snapPeers1[0]["endpoint"])
            assertEquals("udp-direct", snapPeers1[0]["transport"])
            assertEquals(1700000123000L, snapPeers1[0]["lastHandshakeMs"])
            assertEquals(1024L, snapPeers1[0]["rxBytes"])
            assertEquals(2048L, snapPeers1[0]["txBytes"])
            assertEquals(7, snapPeers1[0]["rttMs"])
            assertEquals(initialConnectedAt, FluxpeerBridge.snapshot["connectedAtMs"])

            val stats2 = """{"peers":[{"name":"office-mac","pubkey":"${"a".repeat(64)}","endpoint":"203.0.113.10:51820","transport":"udp-direct","lastHandshakeMs":1700000125000,"rxBytes":8192,"txBytes":16384,"rttMs":5}]}"""
            service.onStats(first, stats2); drain()
            @Suppress("UNCHECKED_CAST")
            val snapPeers2 = FluxpeerBridge.snapshot["peers"] as List<Map<String, Any?>>
            assertEquals(8192L, snapPeers2[0]["rxBytes"])
            assertEquals(16384L, snapPeers2[0]["txBytes"])
            assertEquals(5, snapPeers2[0]["rttMs"])
            assertEquals(initialConnectedAt, FluxpeerBridge.snapshot["connectedAtMs"])

            // Rebuild engine to a new generation and verify stale stats from `first` are ignored.
            val changed = routes().put("subnets", org.json.JSONArray(listOf("192.0.2.0/24")))
            service.onRoutes(first, changed.toString()); drain()
            val second = engine.generations.last()
            assertNotEquals(first, second)
            service.onRoutes(second, changed.toString()); service.onReady(second); drain()

            service.onStats(first, stats1); drain()
            @Suppress("UNCHECKED_CAST")
            val afterStale = FluxpeerBridge.snapshot["peers"] as List<Map<String, Any?>>
            assertTrue("stale generation stats must be dropped", afterStale.isEmpty())

            val statsSecond = """{"peers":[{"name":"linux-box","pubkey":"${"b".repeat(64)}","endpoint":null,"transport":"relay","lastHandshakeMs":null,"rxBytes":512,"txBytes":768,"rttMs":null}]}"""
            service.onStats(second, statsSecond); drain()
            @Suppress("UNCHECKED_CAST")
            val snapPeersSecond = FluxpeerBridge.snapshot["peers"] as List<Map<String, Any?>>
            assertEquals(1, snapPeersSecond.size)
            assertEquals("linux-box", snapPeersSecond[0]["name"])
            assertNull(snapPeersSecond[0]["endpoint"])
            assertEquals("relay", snapPeersSecond[0]["transport"])
            assertNull(snapPeersSecond[0]["lastHandshakeMs"])
            assertNull(snapPeersSecond[0]["rttMs"])
            assertEquals(512L, snapPeersSecond[0]["rxBytes"])
            assertEquals(768L, snapPeersSecond[0]["txBytes"])

            // Forced-relay disconnect must honestly report "connecting" instead of fake-green "connected".
            val forcedRelayDown = """{"forceRelay":true,"relayConnected":false,"peers":[]}"""
            service.onStats(second, forcedRelayDown); drain()
            assertEquals("connecting", FluxpeerBridge.snapshot["state"])
            val forcedRelayUp = """{"forceRelay":true,"relayConnected":true,"peers":[]}"""
            service.onStats(second, forcedRelayUp); drain()
            assertEquals("connected", FluxpeerBridge.snapshot["state"])

            // Engine config forwards pq_private_seed when enrolled with ML-DSA-65.
            val pqRec = record().put("pq_private_seed", "cc".repeat(32))
            assertEquals("cc".repeat(32), AndroidNodeConfig.engine(pqRec).optString("pq_private_seed"))

            // Bootstrap control retry diagnostics surface before onReady without fake-green connected.
            val changed2 = routes().put("subnets", org.json.JSONArray(listOf("198.51.100.0/24")))
            service.onRoutes(second, changed2.toString()); drain()
            val third = engine.generations.last()
            service.onStats(third, """{"peers":[],"bootstrapStatus":"retrying","retryAttempt":2,"lastControlError":"Control server unreachable (attempt 2): timed out"}"""); drain()
            assertEquals("connecting", FluxpeerBridge.snapshot["state"])
            assertEquals("Control server unreachable (attempt 2): timed out", FluxpeerBridge.snapshot["lastControlError"])
            assertEquals(2, FluxpeerBridge.snapshot["retryAttempt"])
        } finally { controller.destroy(); drain(); peers.forEach { it.close() } }
    }
}
