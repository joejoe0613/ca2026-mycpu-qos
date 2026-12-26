// SPDX-License-Identifier: MIT
package mycpu.soc.qos

import chisel3._
import chisel3.util._
import mycpu.soc.{Axi4LiteIO, Axi4LiteReadChannel, Axi4LiteWriteChannel}

/** T5 instruction timing and a single serialized burst port. The caller
  * decodes RAM addresses. The data port takes the low address bits as in B0.
  * H and waitCycles are elaboration parameters. One AXI transaction at a time.
  */
class QosRam(words: Int, syncRead: Boolean, h: Int = 0, waitCycles: Int = 0,
             checkSubset: Boolean = true) extends Module {
  require(words >= 2 && isPow2(words))
  require(h >= 0 && h <= 15 && waitCycles >= 0 && waitCycles <= 255)
  val io = IO(new Bundle {
    val i = Flipped(new Axi4LiteIO)
    val d = Flipped(new Axi4IO)
    val load = Input(Valid(new riscv.LoadPort))
  })
  private val d = io.d
  Axi4Checker(d, checkSubset = checkSubset)
  private def index(x: UInt): UInt = x(log2Ceil(words) + 1, 2)
  private val sync = Option.when(syncRead)(
    SyncReadMem(words, Vec(4, UInt(8.W)), SyncReadMem.WriteFirst))
  private val comb = Option.when(!syncRead)(Mem(words, Vec(4, UInt(8.W))))
  private val ir = Module(new Axi4LiteReadChannel(syncRead))
  private val iw = Module(new Axi4LiteWriteChannel(refuse = true))
  ir.io.ar <> io.i.ar
  ir.io.r <> io.i.r
  ir.io.waits := waitCycles.U
  iw.io.aw <> io.i.aw
  iw.io.w <> io.i.w
  iw.io.b <> io.i.b
  private val pc = index(ir.io.read.bits)
  ir.io.data := sync.map(_.read(pc, ir.io.read.valid)).getOrElse(comb.get(pc)).asUInt

  private val states = Enum(4)
  private val idle = states(0)
  private val read = states(1)
  private val write = states(2)
  private val reply = states(3)
  private val state = RegInit(idle)
  private val delay = RegInit(0.U(17.W))
  private val left = RegInit(0.U(9.W))
  private val addr = Reg(UInt(32.W))
  private val err = RegInit(false.B)
  private val id = Reg(UInt(1.W))
  private val last = left === 1.U
  d.r.valid := (state === read) && (delay === 0.U)
  d.r.bits.last := last
  d.r.bits.id := id
  d.r.bits.resp := Mux(err, Axi4.SlvErr.U, Axi4.Okay.U)
  d.b.valid := (state === reply) && (delay === 0.U)
  d.b.bits.id := id
  d.b.bits.resp := Mux(err, Axi4.SlvErr.U, Axi4.Okay.U)
  private val free = (state === idle) || (d.r.fire && last) || d.b.fire

  // Buffer either first write channel. A late second channel joins without
  // a further cycle. A partial write reserves the port until B.
  private val gotA = RegInit(false.B)
  private val gotW = RegInit(false.B)
  private val savedA = RegEnable(d.aw.bits, d.aw.fire)
  private val savedW = RegEnable(d.w.bits, d.w.fire)
  private val aw = Mux(gotA, savedA, d.aw.bits)
  private val w = Mux(gotW, savedW, d.w.bits)
  d.ar.ready := free && !gotA && !gotW
  d.aw.ready := free && !gotA && !d.ar.fire
  d.w.ready := ((state === write) && (delay === 0.U)) || (free && !gotW && !d.ar.fire)
  private val first = free && (gotA || d.aw.fire) && (gotW || d.w.fire)
  private val more = (state === write) && d.w.fire
  when(free) {
    gotA := (gotA || d.aw.fire) && !first
    gotW := (gotW || d.w.fire) && !first
  }

  // Launch a read on AR or on transfer of the prior non-final beat.
  private val fetch = d.ar.fire || (d.r.fire && !last)
  private val at = Mux(d.ar.fire, d.ar.bits.addr, addr)
  private val data = if (syncRead) {
    val raw = sync.get.read(index(at), fetch).asUInt
    val fresh = RegNext(fetch, false.B)
    Mux(fresh, raw, RegEnable(raw, fresh))
  } else RegEnable(comb.get(index(at)).asUInt, fetch)
  d.r.bits.data := Mux(err, 0.U, data)

  private val store = (first && Axi4.supported(aw)) || (more && !err)
  private val wa = Mux(io.load.valid, io.load.bits.addr, Mux(first, aw.addr, addr))
  private val wd = Mux(io.load.valid, io.load.bits.data, w.data)
  private val mask = Mux(io.load.valid, 15.U(4.W), w.strb)
  when(io.load.valid || store) {
    sync.getOrElse(comb.get).write(index(wa), wd.asTypeOf(Vec(4, UInt(8.W))), mask.asBools)
  }

  // Present the next aligned word even for an unaligned initial byte address.
  private def nextWord(x: UInt): UInt = Cat(x(31, 2) + 1.U, 0.U(2.W))
  private val tailWait = Reg(UInt(17.W))
  when(delay.orR) { delay := delay - 1.U }
  when(free) { state := idle }
  when(d.ar.fire) {
    state := read
    addr := nextWord(d.ar.bits.addr)
    left := Axi4.beats(d.ar.bits)
    delay := (h + waitCycles).U
    err := !Axi4.supported(d.ar.bits)
    id := d.ar.bits.id
  }.elsewhen(d.r.fire && !last) {
    addr := nextWord(addr)
    left := left - 1.U
    delay := waitCycles.U
  }.elsewhen(first) {
    addr := nextWord(aw.addr)
    id := aw.id
    err := !Axi4.supported(aw)
    left := aw.len
    tailWait := Axi4.beats(aw) * waitCycles.U
    state := Mux(aw.len === 0.U, reply, write)
    delay := Mux(aw.len === 0.U, (h + waitCycles).U, h.U)
  }.elsewhen(more) {
    left := left - 1.U
    addr := nextWord(addr)
    when(last) {
      state := reply
      delay := tailWait
    }
  }
}
