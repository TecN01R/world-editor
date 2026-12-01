#if canImport(llama)   // llama.cpp has no simulator build: the scenes run Apple's model
import Accelerate
import Foundation
import WriterCore
import llama

/// NVIDIA's DFlash helper for the companion's model (docs/models.md): a small model that guesses
/// the next tokens a block at a time, for the model to check in one pass (`Speculation`), so it
/// writes what it would have written, faster (Kevin, 2026-11-30: "I'd like to try to get it up to
/// like 45 if possible"). llama.cpp's own driver for it (`common_speculative_impl_draft_dflash`,
/// release b12633) is in its `common` library, which the Apple framework leaves out: this is that
/// driver, by the framework's own calls, with the model's inner state handed over through host
/// memory (the framework has no device-buffer path for it).
///
/// The helper reads the model's inner state at a few of its layers for every token the model
/// reads (`inject`), so its cache follows the model's; from the model's last token it guesses a
/// block in one pass (`guess`). A position it never saw (a picture, read by mtmd) is a gap it
/// guesses past. Used on the model's thread only, with the model (`Loaded`).
final class Helper {
    /// The most guesses it makes a pass: its block, less the token the block starts from (NVIDIA's
    /// block is 8, so 7 guesses; NVIDIA measured 3.4 to 3.9 tokens a pass on a desktop GPU).
    let most: Int

    private let model: OpaquePointer
    private let context: OpaquePointer
    /// The companion's model, whose inner state it reads.
    private let target: OpaquePointer
    /// Its batches: a block to guess from, and the model's inner state to read.
    private let blockBatch: OpaquePointer
    private let stateBatch: OpaquePointer
    /// The model's layers it reads, and their width.
    private let layers: [Int32]
    private let width: Int
    /// The token standing for each place it guesses.
    private let mask: llama_token
    private let vocabulary: Int
    private let batchRows: Int
    /// The model's inner state for the rows being handed over, its layers side by side.
    private var features: [Float] = []

    /// Loads the helper for `target` (a context of `targetModel`), with room for `sequences`
    /// sequences of `room` tokens each, as the model's. Nil, with a line in the log, if the file
    /// isn't NVIDIA's DFlash helper or won't load; a file that won't load is removed, so it's
    /// downloaded again.
    static func load(path: String, target: OpaquePointer, targetModel: OpaquePointer, sequences: UInt32, room: UInt32) -> Helper? {
        let clock = ContinuousClock(), began = clock.now
        var params = llama_model_default_params()
        params.n_gpu_layers = 999
        params.load_mode = LLAMA_LOAD_MODE_MMAP
        guard let model = llama_model_load_from_file(path, params) else {
            DiagnosticLog.shared.note("HELPER FAILED", .word("because", "didn't load"))
            try? FileManager.default.removeItem(atPath: path)
            return nil
        }
        let count = Int(llama_model_target_layer_ids_n(model))
        guard llama_model_dflash_variant(model) == LLAMA_DFLASH_VARIANT_DFLASH, count > 0,
              let ids = llama_model_target_layer_ids(model) else {
            DiagnosticLog.shared.note("HELPER FAILED", .word("because", "not DFlash"))
            llama_model_free(model)
            return nil
        }
        let block = Int(meta(model, "dflash.block_size") ?? "") ?? 16
        var made = llama_context_default_params()
        made.n_ctx = room * sequences
        made.n_batch = 512
        made.n_ubatch = 512
        made.n_seq_max = sequences
        made.n_rs_seq = 0
        made.n_outputs_max = UInt32(max(block, Int(sequences)))   // a block's guesses
        made.swa_full = false   // its layers keep only their window
        made.kv_unified = false
        made.ctx_other = target
        guard let context = llama_init_from_model(model, made),
              let blockBatch = llama_batch_ext_init(context), let stateBatch = llama_batch_ext_init(context),
              let vocab = llama_model_get_vocab(model) else {
            DiagnosticLog.shared.note("HELPER FAILED", .word("because", "no context"))
            llama_model_free(model)
            return nil
        }
        let helper = Helper(model: model, context: context, target: target, blockBatch: blockBatch, stateBatch: stateBatch,
                            layers: Array(UnsafeBufferPointer(start: ids, count: count)),
                            width: Int(llama_model_n_embd(targetModel)), mask: llama_vocab_mask(vocab),
                            vocabulary: Int(llama_vocab_n_tokens(vocab)), most: block - 1)
        // The model hands over its inner state at those layers with every pass from now on.
        for layer in helper.layers { llama_set_embeddings_layer_inp(target, UInt32(layer), true) }
        llama_set_embeddings_nextn(context, true, true)
        llama_set_causal_attn(context, meta(model, "dflash.attention.causal") == "true")   // a block sees itself whole
        DiagnosticLog.shared.note("HELPER", .gigabytes("model", llama_model_size(model)), .count("block", block),
                                  .count("layers read", count), .seconds("loaded in", clock.now - began),
                                  .gigabytes("memory left", os_proc_available_memory()))
        return helper
    }

    private init(model: OpaquePointer, context: OpaquePointer, target: OpaquePointer, blockBatch: OpaquePointer,
                 stateBatch: OpaquePointer, layers: [Int32], width: Int, mask: llama_token, vocabulary: Int, most: Int) {
        self.model = model
        self.context = context
        self.target = target
        self.blockBatch = blockBatch
        self.stateBatch = stateBatch
        self.layers = layers
        self.width = width
        self.mask = mask
        self.vocabulary = vocabulary
        self.most = most
        batchRows = Int(llama_n_ubatch(context))
    }

    deinit {
        for layer in layers { llama_set_embeddings_layer_inp(target, UInt32(layer), false) }
        llama_batch_ext_free(blockBatch)
        llama_batch_ext_free(stateBatch)
        llama_free(context)
        llama_model_free(model)
    }

    /// Hands over the model's inner state for the `rows` tokens of its last pass, read at
    /// positions from `start` of `sequence`, into the helper's cache. False if llama.cpp refused.
    func inject(rows: Int, at start: Int, sequence: llama_seq_id) -> Bool {
        let rowWidth = layers.count * width
        var done = 0
        while done < rows {
            let chunk = min(batchRows, rows - done)
            if features.count < chunk * rowWidth { features = [Float](repeating: 0, count: chunk * rowWidth) }
            for (k, layer) in layers.enumerated() {
                guard let source = llama_get_embeddings_layer_inp(target, UInt32(layer)) else { return false }
                features.withUnsafeMutableBufferPointer { into in
                    for row in 0..<chunk {
                        (into.baseAddress! + row * rowWidth + k * width)
                            .update(from: source + (done + row) * width, count: width)
                    }
                }
            }
            let status = features.withUnsafeBufferPointer { rowsOf -> Int32 in
                llama_batch_ext_clear(stateBatch)
                for row in 0..<chunk {
                    let embedding = llama_embd(data: rowsOf.baseAddress! + row * rowWidth, n_rows: 1, n_embd: rowWidth)
                    let index = llama_batch_ext_add_embd(stateBatch, sequence, embedding)
                    guard index >= 0 else { return -1 }
                    let position = llama_pos(start + done + row)
                    var positions: [llama_pos] = [position, position, position, 0]   // as llama.cpp's batch sets them
                    guard llama_batch_ext_set_pos(stateBatch, index, &positions) else { return -1 }
                }
                return llama_process(context, LLAMA_PROCESS_TYPE_DECODE, stateBatch)
            }
            guard status == 0 else { return false }
            done += chunk
        }
        return true
    }

    /// Its guesses for the tokens after `last`, which the model is to read at `position` of
    /// `sequence`: at most `limit`, its most likely at each place. None if llama.cpp refused.
    func guess(after last: llama_token, at position: Int, sequence: llama_seq_id, limit: Int) -> [llama_token] {
        let count = min(limit, most)
        guard count > 0 else { return [] }
        llama_batch_ext_clear(blockBatch)
        for row in 0...count {
            let index = llama_batch_ext_add_token(blockBatch, sequence, row == 0 ? last : mask)
            var at = llama_pos(position + row)
            guard index >= 0, llama_batch_ext_set_pos(blockBatch, index, &at) else { return [] }
            _ = llama_batch_ext_set_output_logits(blockBatch, index, true)
        }
        let status = llama_process(context, LLAMA_PROCESS_TYPE_DECODE, blockBatch)
        defer { trim(sequence, from: position) }   // the block isn't context: the model's next pass is
        guard status == 0 else { return [] }
        var guesses: [llama_token] = []
        for row in 1...count {
            guard let logits = llama_get_logits_ith(context, Int32(row)) else { break }
            var best: Float = 0
            var index: vDSP_Length = 0
            vDSP_maxvi(logits, 1, &best, &index, vDSP_Length(vocabulary))
            guesses.append(llama_token(index))
        }
        return guesses
    }

    /// Takes back what its cache holds of `sequence` from `position` on, as the model's is
    /// (rejected guesses, a prompt read again from there); all of it if that can't be done.
    func trim(_ sequence: llama_seq_id, from position: Int) {
        let memory = llama_get_memory(context)
        if !llama_memory_seq_rm(memory, sequence, llama_pos(position), -1) {
            _ = llama_memory_seq_rm(memory, sequence, -1, -1)
        }
    }

    /// A text value of the helper's file, by its key.
    private static func meta(_ model: OpaquePointer, _ key: String) -> String? {
        var buffer = [CChar](repeating: 0, count: 64)
        guard llama_model_meta_val_str(model, key, &buffer, buffer.count) >= 0 else { return nil }
        return String(decoding: buffer.prefix { $0 != 0 }.map { UInt8(bitPattern: $0) }, as: UTF8.self)
    }
}
#endif
