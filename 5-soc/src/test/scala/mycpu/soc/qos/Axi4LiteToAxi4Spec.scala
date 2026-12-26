// SPDX-License-Identifier: MIT
package mycpu.soc.qos

import chisel3._
import chisel3.simulator.scalatest.ChiselSim
import org.scalatest.flatspec.AnyFlatSpec

class Axi4LiteToAxi4Spec extends AnyFlatSpec with ChiselSim {
  "The CPU adapter" should "preserve byte lanes, channel skew, errors and zero-gap handoff" in {
    simulate(new Axi4LiteToAxi4) { c =>
      val l = c.io.lite
      val a = c.io.axi
      def checkAddr(x: Axi4Addr, addr: BigInt): Unit = {
        x.addr.expect(addr.U)
        x.size.expect(2.U)
        x.burst.expect(1.U)
        x.id.expect(0.U)
        x.cache.expect(0.U)
        x.len.expect(0.U)
      }
      l.ar.valid.poke(false.B)
      l.ar.bits.addr.poke(0.U)
      l.r.ready.poke(false.B)
      l.b.ready.poke(true.B)
      a.ar.ready.poke(true.B)
      a.b.valid.poke(false.B)
      a.b.bits.id.poke(0.U)
      a.b.bits.resp.poke(0.U)
      a.r.valid.poke(false.B)
      a.r.bits.id.poke(0.U)
      a.r.bits.resp.poke(0.U)
      a.r.bits.last.poke(true.B)
      a.r.bits.data.poke(0.U)
      val base = BigInt("80000ffc", 16)
      for ((mask, lane) <- Seq((1, 0), (2, 1), (4, 2), (8, 3), (3, 0), (12, 2), (15, 0))) {
        val addr = base + lane
        val data = BigInt("deadbeef", 16)
        l.aw.valid.poke(true.B)
        l.aw.bits.addr.poke(addr.U)
        l.w.valid.poke(true.B)
        l.w.bits.data.poke(data.U)
        l.w.bits.strb.poke(mask.U)
        a.aw.ready.poke((mask != 1).B)
        a.w.ready.poke((mask != 2).B)
        a.aw.valid.expect(true.B)
        a.w.valid.expect(true.B)
        l.aw.ready.expect((mask != 1).B)
        l.w.ready.expect((mask != 2).B)
        checkAddr(a.aw.bits, addr)
        a.w.bits.data.expect(data.U)
        a.w.bits.strb.expect(mask.U)
        a.w.bits.last.expect(true.B)
        c.clock.step()
        if (mask == 1 || mask == 2) {
          l.aw.valid.poke((mask == 1).B)
          l.w.valid.poke((mask == 2).B)
          a.aw.ready.poke(true.B)
          a.w.ready.poke(true.B)
          c.clock.step()
        }
        l.aw.valid.poke(false.B)
        l.w.valid.poke(false.B)
        a.b.valid.poke(true.B)
        a.b.bits.resp.poke(2.U)
        l.b.valid.expect(true.B)
        l.b.bits.resp.expect(2.U)
        a.b.ready.expect(true.B)
        l.ar.valid.poke(true.B)
        l.ar.bits.addr.poke(addr.U)
        a.ar.valid.expect(true.B)
        l.ar.ready.expect(true.B)
        checkAddr(a.ar.bits, addr)
        c.clock.step()
        a.b.valid.poke(false.B)
        l.ar.valid.poke(false.B)
        a.r.valid.poke(true.B)
        a.r.bits.data.poke(data.U)
        a.r.bits.resp.poke(2.U)
        l.r.valid.expect(true.B)
        l.r.bits.data.expect(data.U)
        l.r.bits.resp.expect(2.U)
        a.r.ready.expect(false.B)
        c.clock.step()
        l.r.ready.poke(true.B)
        a.r.ready.expect(true.B)
        c.clock.step()
        a.r.valid.poke(false.B)
        l.r.ready.poke(false.B)
      }
    }
  }
}
