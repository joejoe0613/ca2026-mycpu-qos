// SPDX-License-Identifier: MIT
package mycpu.soc.qos

import chisel3._
import chisel3.simulator.scalatest.ChiselSim
import java.nio.file.{Files, Paths}
import org.scalatest.BeforeAndAfterAll
import org.scalatest.flatspec.AnyFlatSpec

class QosRamSpec extends AnyFlatSpec with ChiselSim with BeforeAndAfterAll {
  // Keep standalone evidence separate until QosSpec checks the integrated port.
  private val rows = scala.collection.mutable.ArrayBuffer.empty[String]
  override protected def afterAll(): Unit = {
    try {
      if (rows.size == 10 * 16 * 4) {
        val root = Paths.get(sys.props.getOrElse("mycpu.root", "."))
        val folder = root.resolve("results/qos/verify")
        Files.createDirectories(folder)
        val header = "H,w,pair,B,expected_cycle,observed_cycle,idle_cycles"
        Files.writeString(folder.resolve("timing-ram.csv"), (header +: rows).mkString("", "\n", "\n"))
      }
    } finally super.afterAll()
  }

  private class Driver(c: QosRam, h: Int, w: Int) {
    val d = c.io.d
    val i = c.io.i
    val load = c.io.load
    var cycle = 0
    def tick(): Unit = {
      c.clock.step()
      cycle += 1
    }
    load.valid.poke(false.B)
    load.bits.addr.poke(0.U)
    load.bits.data.poke(0.U)
    i.aw.valid.poke(false.B)
    i.w.valid.poke(false.B)
    i.b.ready.poke(true.B)
    i.ar.valid.poke(false.B)
    i.r.ready.poke(true.B)
    for (ch <- Seq(d.ar, d.aw)) {
      ch.valid.poke(false.B)
      ch.bits.addr.poke(0.U)
      ch.bits.id.poke(0.U)
      ch.bits.burst.poke(1.U)
      ch.bits.size.poke(2.U)
      ch.bits.cache.poke(2.U)
      ch.bits.len.poke(0.U)
    }
    d.w.valid.poke(false.B)
    d.w.bits.strb.poke(15.U)
    d.w.bits.data.poke(0.U)
    d.w.bits.last.poke(true.B)
    d.r.ready.poke(true.B)
    d.b.ready.poke(true.B)

    // Enter on a free or retiring cycle. Leave on the final response cycle,
    // so the next call must succeed without an extra clock edge.
    def txn(write: Boolean, n: Int, error: Boolean = false): Unit = {
      val req = if (write) d.aw else d.ar
      req.valid.poke(true.B)
      req.bits.len.poke((n-1).U)
      req.ready.expect(true.B)
      val end = h + n*(1+w)
      var sent = 0
      var received = 0
      for (t <- 0 until end) {
        if (write && sent < n) {
          d.w.valid.poke(true.B)
          d.w.bits.last.poke((sent == n-1).B)
          d.w.bits.data.poke((sent + (if (error) 99 else 1)).U)
          val ready = t == 0 || t > h
          d.w.ready.expect(ready.B)
          if (ready) sent += 1
        } else d.w.valid.poke(false.B)
        tick()
        req.valid.poke(false.B)
        val beat = !write && t+1 == h + (received+1)*(1+w)
        d.r.valid.expect(beat.B)
        d.b.valid.expect((write && t+1 == end).B)
        if (beat) {
          received += 1
          d.r.bits.last.expect((received == n).B)
          d.r.bits.resp.expect((if (error) 2 else 0).U)
          if (!error) d.r.bits.data.expect(received.U)
        }
      }
      d.w.valid.poke(false.B)
      if (write) d.b.bits.resp.expect((if (error) 2 else 0).U)
      assert((if (write) sent else received) == n)
    }
  }

  for (h <- Seq(0, 1, 2, 4, 15); w <- Seq(0, 1)) {
    it should s"check all lengths and RR RW WR WW boundaries for H=$h w=$w" in {
      simulate(new QosRam(2048, true, h, w)) { c =>
        val driver = new Driver(c, h, w)
        for (n <- 1 to 16) {
          var previous = "W"
          driver.txn(true, n)
          var retired = driver.cycle
          for (op <- Seq("W", "R", "R", "W")) {
            val start = driver.cycle
            driver.txn(op == "W", n)
            val elapsed = driver.cycle - start
            val expected = h + n * (1 + w)
            rows += s"$h,$w,$previous$op,$n,$expected,$elapsed,${start - retired}"
            previous = op
            retired = driver.cycle
          }
        }
        driver.tick()
      }
    }
  }

  it should "drain unsupported requests without changing memory" in {
    simulate(new QosRam(2048, true, checkSubset = false)) { c =>
      val driver = new Driver(c, 0, 0)
      driver.txn(true, 16)
      driver.txn(true, 256, error = true)
      driver.txn(false, 256, error = true)
      driver.txn(false, 16)
      driver.tick()
    }
  }

  for (sync <- Seq(true, false)) {
    it should s"share loaded data, apply byte masks and hold stalled responses with sync=$sync" in {
      simulate(new QosRam(2048, sync)) { c =>
        val x = new Driver(c, 0, 0)
        val d = x.d
        val i = x.i
        x.load.valid.poke(true.B)
        x.load.bits.data.poke("h12345678".U)
        x.tick()
        x.load.valid.poke(false.B)
        d.w.valid.poke(true.B)
        d.w.bits.strb.poke(2.U)
        d.w.bits.data.poke("h0000ab00".U)
        d.w.ready.expect(true.B)
        x.tick()
        d.w.valid.poke(false.B)
        d.aw.valid.poke(true.B)
        d.aw.bits.addr.poke(1.U)
        d.aw.ready.expect(true.B)
        d.b.ready.poke(false.B)
        x.tick()
        d.aw.valid.poke(false.B)
        for (_ <- 1 to 3) { d.b.valid.expect(true.B); x.tick() }
        d.b.ready.poke(true.B)
        d.ar.valid.poke(true.B)
        d.ar.ready.expect(true.B)
        i.ar.valid.poke(true.B)
        i.ar.bits.addr.poke(0.U)
        i.ar.ready.expect(true.B)
        d.r.ready.poke(false.B)
        x.tick()
        d.ar.valid.poke(false.B)
        i.ar.valid.poke(false.B)
        i.r.valid.expect(true.B)
        i.r.bits.data.expect("h1234ab78".U)
        for (_ <- 1 to 3) {
          d.r.valid.expect(true.B)
          d.r.bits.data.expect("h1234ab78".U)
          x.tick()
        }
        d.r.ready.poke(true.B)
        x.tick()
        d.r.valid.expect(false.B)
      }
    }
  }
}
