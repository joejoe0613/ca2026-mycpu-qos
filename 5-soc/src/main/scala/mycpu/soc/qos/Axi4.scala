// SPDX-License-Identifier: MIT
package mycpu.soc.qos

import chisel3._
import chisel3.util.Decoupled

/** MyCPU shared data port. Keep full LEN so QosRam can drain unsupported bursts. */
object Axi4 {
  val Okay = 0
  val SlvErr = 2
  val Incr = 1
  val Word = 2
  val MaxBeats = 16

  def beats(a: Axi4Addr): UInt = a.len +& 1.U

  // INCR's first beat may start at a byte offset (CPU byte/halfword access).
  // Count from the aligned word, including the final byte of the final beat.
  def crosses4K(a: Axi4Addr): Bool =
    (a.addr(11, 2) +& beats(a)) > 1024.U

  def supported(a: Axi4Addr): Bool =
    (a.id === 0.U) && (a.burst === Incr.U) && (a.size === Word.U) &&
      (a.len < MaxBeats.U) && !crosses4K(a)
}

class Axi4Addr extends Bundle {
  val id = UInt(1.W)
  val addr = UInt(32.W)
  val len = UInt(8.W)
  val size = UInt(3.W)
  val burst = UInt(2.W)
  val cache = UInt(4.W)
}

class Axi4Write extends Bundle {
  val data = UInt(32.W)
  val strb = UInt(4.W)
  val last = Bool()
}

class Axi4WriteResp extends Bundle {
  val id = UInt(1.W)
  val resp = UInt(2.W)
}

class Axi4Read extends Bundle {
  val id = UInt(1.W)
  val data = UInt(32.W)
  val resp = UInt(2.W)
  val last = Bool()
}

/** Master-facing directions, as in T5's Axi4LiteIO. */
class Axi4IO extends Bundle {
  val aw = Decoupled(new Axi4Addr)
  val w = Decoupled(new Axi4Write)
  val b = Flipped(Decoupled(new Axi4WriteResp))
  val ar = Decoupled(new Axi4Addr)
  val r = Flipped(Decoupled(new Axi4Read))
}
