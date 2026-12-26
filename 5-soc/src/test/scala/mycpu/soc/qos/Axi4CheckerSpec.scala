// SPDX-License-Identifier: MIT
package mycpu.soc.qos

import chisel3._
import chisel3.simulator.Exceptions.AssertionFailed
import chisel3.simulator.scalatest.ChiselSim
import org.scalatest.flatspec.AnyFlatSpec

class Axi4CheckerSpec extends AnyFlatSpec with ChiselSim {
  private class Driver(c: Axi4Checker) {
    val a = c.io.axi
    def defaults(): Unit = {
      for (ch <- Seq(a.aw, a.ar)) {
        ch.valid.poke(false.B)
        ch.ready.poke(true.B)
        ch.bits.addr.poke(0.U)
        ch.bits.id.poke(0.U)
        ch.bits.len.poke(0.U)
        ch.bits.burst.poke(1.U)
        ch.bits.size.poke(2.U)
        ch.bits.cache.poke(0.U)
      }
      a.r.valid.poke(false.B)
      a.r.ready.poke(true.B)
      a.r.bits.data.poke(0.U)
      a.r.bits.resp.poke(0.U)
      a.r.bits.id.poke(0.U)
      a.r.bits.last.poke(true.B)
      a.w.valid.poke(false.B)
      a.w.ready.poke(true.B)
      a.w.bits.data.poke(0.U)
      a.w.bits.strb.poke(15.U)
      a.w.bits.last.poke(true.B)
      a.b.valid.poke(false.B)
      a.b.ready.poke(true.B)
      a.b.bits.resp.poke(0.U)
      a.b.bits.id.poke(0.U)
    }
    defaults()
    def tick(): Unit = {
      c.clock.step()
      defaults()
    }
    def ar(len: Int = 0, addr: Int = 0): Unit = {
      a.ar.valid.poke(true.B)
      a.ar.bits.len.poke(len.U)
      a.ar.bits.addr.poke(addr.U)
    }
    def aw(len: Int = 0): Unit = {
      a.aw.valid.poke(true.B)
      a.aw.bits.len.poke(len.U)
    }
    def w(last: Boolean = true): Unit = {
      a.w.valid.poke(true.B)
      a.w.bits.last.poke(last.B)
    }
    def r(last: Boolean = true): Unit = {
      a.r.valid.poke(true.B)
      a.r.bits.last.poke(last.B)
    }
    def b(): Unit = a.b.valid.poke(true.B)
  }

  private def run(strict: Boolean = true)(body: Driver => Unit): Unit =
    simulate(new Axi4Checker(dma = true, checkSubset = strict)) { c =>
      val d = new Driver(c)
      body(d)
      d.tick()
    }

  private def reject(rule: String)(body: Driver => Unit): Unit = {
    val failure = intercept[AssertionFailed] { run()(body) }
    assert(failure.getMessage.contains("QOS-AXI " + rule), failure.getMessage)
  }

  "Axi4Checker" should "accept 16 beats and all four same-cycle handoffs" in {
    run() { d =>
      d.ar(15, 0xfc0)
      d.tick()
      for (_ <- 1 to 15) { d.r(false); d.tick() }
      d.r(); d.ar(0, 0xfff); d.tick()
      d.r(); d.aw(1); d.w(false); d.tick()
      d.w(); d.a.w.ready.poke(false.B); d.tick()
      d.w(); d.tick()
      d.b(); d.aw(); d.w(); d.tick()
      d.b(); d.ar(); d.tick()
      d.r(); d.tick()
    }
  }

  it should "accept W before AW and AW before W" in {
    run() { d =>
      d.w(false); d.tick()
      d.w(); d.tick()
      d.aw(1); d.tick()
      d.b(); d.tick()
      d.aw(); d.tick()
      d.w(); d.tick()
      d.b(); d.tick()
    }
  }

  it should "track all 256 beats in deliberate unsupported-request mode" in {
    run(strict = false) { d =>
      d.ar(255); d.tick()
      for (i <- 1 to 256) {
        d.r(i == 256)
        d.a.r.bits.resp.poke(2.U)
        d.tick()
      }
      d.aw(255); d.tick()
      for (i <- 1 to 256) { d.w(i == 256); d.tick() }
      d.b(); d.a.b.bits.resp.poke(2.U); d.tick()
    }
  }

  it should "catch WLAST changing on acceptance even before AW" in {
    reject("W payload changed") { d =>
      d.w(false); d.a.w.ready.poke(false.B); d.tick()
      d.w(); d.tick()
    }
  }

  it should "catch dropped VALID" in {
    reject("AR VALID dropped") { d =>
      d.ar(); d.a.ar.ready.poke(false.B); d.tick()
      d.tick()
    }
  }

  it should "catch a premature RLAST" in {
    reject("RLAST position") { d => d.ar(3); d.tick(); d.r(); d.tick() }
  }

  it should "catch a missing WLAST" in {
    reject("WLAST") { d => d.aw(); d.w(false); d.tick() }
  }

  it should "catch a crossing at the last word of a page" in {
    reject("AR crosses 4 KiB") { d => d.ar(1, 0xffc); d.tick() }
  }

  it should "catch a 17-beat request in normal mode" in {
    reject("AW unsupported") { d => d.aw(16); d.tick() }
  }

  it should "catch two transactions in flight" in {
    reject("write during read") { d => d.ar(); d.tick(); d.aw(); d.tick() }
  }

  it should "catch a bubble between DMA write beats" in {
    reject("DMA WVALID gap") { d => d.aw(1); d.w(false); d.tick(); d.tick() }
  }

  it should "catch a B response before WLAST" in {
    reject("B before complete write") { d => d.aw(); d.tick(); d.b(); d.tick() }
  }
}
