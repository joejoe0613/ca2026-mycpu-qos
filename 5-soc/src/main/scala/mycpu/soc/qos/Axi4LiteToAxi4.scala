// SPDX-License-Identifier: MIT
package mycpu.soc.qos

import chisel3._
import mycpu.soc.{Axi4LiteAddr, Axi4LiteIO}

/** CPU RAM path only. The T5 CPU issues one transaction at a time.
  * Forward AW and W independently. The downstream port must accept skew
  * or wait for both channels before accepting either one.
  */
class Axi4LiteToAxi4 extends Module {
  val io = IO(new Bundle {
    val lite = Flipped(new Axi4LiteIO)
    val axi = new Axi4IO
  })
  private val l = io.lite
  private val a = io.axi

  private def address(out: Axi4Addr, in: Axi4LiteAddr): Unit = {
    out.id := 0.U
    out.addr := in.addr
    out.len := 0.U
    out.size := Axi4.Word.U
    out.burst := Axi4.Incr.U
    out.cache := 0.U
  }
  address(a.ar.bits, l.ar.bits)
  a.ar.valid := l.ar.valid
  l.ar.ready := a.ar.ready
  address(a.aw.bits, l.aw.bits)
  a.aw.valid := l.aw.valid
  l.aw.ready := a.aw.ready

  a.w.valid := l.w.valid
  l.w.ready := a.w.ready
  a.w.bits.data := l.w.bits.data
  a.w.bits.strb := l.w.bits.strb
  a.w.bits.last := true.B

  l.r.valid := a.r.valid
  a.r.ready := l.r.ready
  l.r.bits.data := a.r.bits.data
  l.r.bits.resp := a.r.bits.resp
  l.b.valid := a.b.valid
  a.b.ready := l.b.ready
  l.b.bits.resp := a.b.bits.resp

  Axi4Checker(a)
}
