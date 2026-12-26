// SPDX-License-Identifier: MIT
package mycpu.soc.qos

import chisel3._
import chisel3.util.DecoupledIO

/** Passive monitor for the single-transaction links of the MyCPU project.
  * Set dma on DMA-only links. Use checkSubset=false only for deliberate
  * unsupported requests. Handshake, ordering and LAST checks remain active.
  */
class Axi4Checker(dma: Boolean = false, checkSubset: Boolean = true) extends Module {
  val io = IO(new Bundle {
    val axi = Input(new Axi4IO)
  })
  private val a = io.axi

  private def watch[T <: Data](name: String, c: DecoupledIO[T]): Unit = {
    val stalled = RegNext(c.valid && !c.ready, false.B)
    val prev = RegNext(c.bits.asUInt)
    when(stalled) {
      assert(c.valid, s"QOS-AXI $name VALID dropped")
      assert(!c.valid || (c.bits.asUInt === prev), s"QOS-AXI $name payload changed")
    }
  }
  watch("AW", a.aw)
  watch("W", a.w)
  watch("B", a.b)
  watch("AR", a.ar)
  watch("R", a.r)

  private def address(name: String, c: DecoupledIO[Axi4Addr]): Unit = {
    if (checkSubset) {
      when(c.valid) {
        assert(!Axi4.crosses4K(c.bits), s"QOS-AXI $name crosses 4 KiB")
        assert(Axi4.supported(c.bits) || Axi4.crosses4K(c.bits), s"QOS-AXI $name unsupported")
      }
    }
  }
  address("AR", a.ar)
  address("AW", a.aw)

  private val rLeft = RegInit(0.U(9.W))
  private val awSeen = RegInit(false.B)
  private val wTotal = RegInit(0.U(9.W))
  private val wCount = RegInit(0.U(9.W))
  private val wDone = RegInit(false.B)
  private val reading = rLeft.orR
  private val writing = awSeen || wCount.orR
  private val retireR = a.r.fire && a.r.bits.last
  private val retireB = a.b.fire

  when(a.r.valid) {
    assert(reading, "QOS-AXI R without AR")
    assert(a.r.bits.last === (rLeft === 1.U), "QOS-AXI RLAST position")
    if (checkSubset) { assert(a.r.bits.id === 0.U, "QOS-AXI RID") }
  }
  when(a.b.valid) {
    assert(awSeen && wDone, "QOS-AXI B before complete write")
    if (checkSubset) { assert(a.b.bits.id === 0.U, "QOS-AXI BID") }
  }

  // Retire old state before accepting a new request on the same edge.
  private val keepR = reading && !retireR
  private val keepW = writing && !retireB
  private val newW = a.aw.fire || a.w.fire
  assert(!(a.ar.fire && (keepR || keepW || newW)), "QOS-AXI overlapping AR")
  assert(!(newW && keepR), "QOS-AXI write during read")
  assert(!(a.aw.fire && awSeen && !retireB), "QOS-AXI second AW")
  assert(!(a.w.fire && wDone && !retireB), "QOS-AXI W after WLAST")
  when(a.ar.fire) {
    rLeft := Axi4.beats(a.ar.bits)
  }.elsewhen(a.r.fire) {
    rLeft := rLeft - 1.U
  }

  // W can precede AW. Check its accumulated length when AW finally arrives.
  private val prior = Mux(retireB, 0.U, wCount)
  private val next = prior +& a.w.fire.asUInt
  private val known = (awSeen && !retireB) || a.aw.fire
  private val total = Mux(a.aw.fire, Axi4.beats(a.aw.bits), wTotal)
  private val done = (wDone && !retireB) || (a.w.fire && a.w.bits.last)
  assert(next <= 256.U, "QOS-AXI too many W beats")
  when(known) {
    assert((next <= total) && (done === (next === total)), "QOS-AXI WLAST position")
    when(a.w.valid && !(wDone && !retireB)) {
      assert(a.w.bits.last === ((prior +& 1.U) === total), "QOS-AXI WLAST offered")
    }
  }
  if (dma) {
    when(wCount.orR && !wDone) {
      assert(a.w.valid, "QOS-AXI DMA WVALID gap")
    }
  }
  awSeen := known
  wCount := next(8, 0)
  wDone := done
  when(a.aw.fire) { wTotal := total }
}

object Axi4Checker {
  def apply(axi: Axi4IO, dma: Boolean = false, checkSubset: Boolean = true): Axi4Checker = {
    val monitor = Module(new Axi4Checker(dma, checkSubset))
    monitor.io.axi :#= axi
    monitor
  }
}
