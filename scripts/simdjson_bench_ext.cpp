#include <cinttypes>
#include <cstdint>
#include <cstdio>
#include <cstdlib>
#include <cstring>
#include <immintrin.h>
#include <string_view>
#include "simdjson.h"

struct Stats {
    uint64_t objs = 0, arrs = 0, keys = 0, strs = 0, nums = 0;
    uint64_t trues = 0, falses = 0, nulls = 0;
    uint64_t key_bytes = 0, str_bytes = 0;
    uint64_t key_hash = 0, str_hash = 0, num_bits = 0;
};

static inline uint64_t fnv1a_bytes(const char *s, size_t n) {
    uint64_t h = 14695981039346656037ULL;
    const auto *p = reinterpret_cast<const uint8_t *>(s);
    for (size_t i = 0; i < n; i++) {
        h = (h ^ static_cast<uint64_t>(p[i])) * 1099511628211ULL;
    }
    return h;
}

static inline uint64_t f64_to_bits(double d) {
    uint64_t b = 0;
    std::memcpy(&b, &d, sizeof(b));
    return b;
}

// Zero-copy JSON string reader matching Blood std.json.Pull.read_str_bytes:
// SIMD-scans for '"', '\\', or control byte (< 0x20) in padded_string;
// borrows directly if unescaped, falls back to simdjson unescape only on '\\'.
static inline simdjson::error_code read_raw_or_unesc(
    simdjson::ondemand::raw_json_string raw,
    simdjson::ondemand::field *opt_field,
    simdjson::ondemand::value *opt_val,
    std::string_view &out
) {
    const char *p = raw.raw();
    const char *q = p;
#if defined(__AVX512BW__) && defined(__AVX512VL__)
    const __m512i vquote = _mm512_set1_epi8('"');
    const __m512i vbs    = _mm512_set1_epi8('\\');
    const __m512i vctrl  = _mm512_set1_epi8(0x20);
    while (true) {
        __m512i v = _mm512_loadu_si512(reinterpret_cast<const void *>(q));
        __mmask64 m = _mm512_cmpeq_epi8_mask(v, vquote)
                    | _mm512_cmpeq_epi8_mask(v, vbs)
                    | _mm512_cmplt_epu8_mask(v, vctrl);
        if (m) {
            unsigned idx = static_cast<unsigned>(__builtin_ctzll(m));
            if (q[idx] == '"') {
                out = std::string_view(p, static_cast<size_t>((q - p) + idx));
                return simdjson::SUCCESS;
            }
            if (opt_field) return opt_field->unescaped_key().get(out);
            return opt_val->get_string().get(out);
        }
        q += 64;
    }
#else
    while (true) {
        unsigned char c = static_cast<unsigned char>(*q);
        if (c == '"') {
            out = std::string_view(p, static_cast<size_t>(q - p));
            return simdjson::SUCCESS;
        }
        if (c == '\\' || c < 0x20) {
            if (opt_field) return opt_field->unescaped_key().get(out);
            return opt_val->get_string().get(out);
        }
        q++;
    }
#endif
}

static simdjson::error_code walk_od_val_zc(simdjson::ondemand::value val, Stats &st);

static simdjson::error_code walk_od_obj_zc(simdjson::ondemand::object obj, Stats &st) {
    st.objs++;
    for (auto field_res : obj) {
        simdjson::ondemand::field field;
        auto err = std::move(field_res).get(field);
        if (err) return err;
        simdjson::ondemand::raw_json_string rk = field.key();
        std::string_view k;
        err = read_raw_or_unesc(rk, &field, nullptr, k);
        if (err) return err;
        st.keys++;
        st.key_bytes += static_cast<uint64_t>(k.size());
        st.key_hash += fnv1a_bytes(k.data(), k.size());
        err = walk_od_val_zc(field.value(), st);
        if (err) return err;
    }
    return simdjson::SUCCESS;
}

static simdjson::error_code walk_od_arr_zc(simdjson::ondemand::array arr, Stats &st) {
    st.arrs++;
    for (auto elem_res : arr) {
        simdjson::ondemand::value v;
        auto err = std::move(elem_res).get(v);
        if (err) return err;
        err = walk_od_val_zc(v, st);
        if (err) return err;
    }
    return simdjson::SUCCESS;
}

static simdjson::error_code walk_od_val_zc(simdjson::ondemand::value val, Stats &st) {
    simdjson::ondemand::json_type t;
    auto err = val.type().get(t);
    if (err) return err;
    switch (t) {
        case simdjson::ondemand::json_type::null: {
            bool is_n = false;
            err = val.is_null().get(is_n);
            if (err || !is_n) return err ? err : simdjson::INCORRECT_TYPE;
            st.nulls++;
            return simdjson::SUCCESS;
        }
        case simdjson::ondemand::json_type::boolean: {
            bool b = false;
            err = val.get_bool().get(b);
            if (err) return err;
            if (b) st.trues++; else st.falses++;
            return simdjson::SUCCESS;
        }
        case simdjson::ondemand::json_type::number: {
            double d = 0.0;
            err = val.get_double().get(d);
            if (err) return err;
            st.nums++;
            st.num_bits += f64_to_bits(d);
            return simdjson::SUCCESS;
        }
        case simdjson::ondemand::json_type::string: {
            simdjson::ondemand::raw_json_string rs;
            err = val.get_raw_json_string().get(rs);
            if (err) return err;
            std::string_view sv;
            err = read_raw_or_unesc(rs, nullptr, &val, sv);
            if (err) return err;
            st.strs++;
            st.str_bytes += static_cast<uint64_t>(sv.size());
            st.str_hash += fnv1a_bytes(sv.data(), sv.size());
            return simdjson::SUCCESS;
        }
        case simdjson::ondemand::json_type::array: {
            simdjson::ondemand::array arr;
            err = val.get_array().get(arr);
            if (err) return err;
            return walk_od_arr_zc(arr, st);
        }
        case simdjson::ondemand::json_type::object: {
            simdjson::ondemand::object obj;
            err = val.get_object().get(obj);
            if (err) return err;
            return walk_od_obj_zc(obj, st);
        }
        default:
            return simdjson::INCORRECT_TYPE;
    }
}

int main(int argc, char **argv) {
    if (argc >= 2 && std::strcmp(argv[1], "info") == 0) {
        std::printf("active=%s builtin=%s\n",
            simdjson::get_active_implementation()->name().c_str(),
            simdjson::builtin_implementation()->name().c_str());
        return 0;
    }
    if (argc < 4) return 2;
    const char *path = argv[2];
    int iters = std::atoi(argv[3]);
    simdjson::padded_string json;
    if (simdjson::padded_string::load(path).get(json)) return 1;

    Stats st;
    simdjson::ondemand::parser parser;
    for (int i = 0; i < iters; i++) {
        simdjson::ondemand::document doc;
        if (parser.iterate(json).get(doc)) return 1;
        simdjson::ondemand::json_type root_t;
        if (doc.type().get(root_t)) return 1;
        simdjson::error_code err = simdjson::SUCCESS;
        if (root_t == simdjson::ondemand::json_type::object) {
            simdjson::ondemand::object obj;
            if (doc.get_object().get(obj)) return 1;
            err = walk_od_obj_zc(obj, st);
        } else if (root_t == simdjson::ondemand::json_type::array) {
            simdjson::ondemand::array arr;
            if (doc.get_array().get(arr)) return 1;
            err = walk_od_arr_zc(arr, st);
        } else {
            simdjson::ondemand::value v;
            if (doc.get_value().get(v)) return 1;
            err = walk_od_val_zc(v, st);
        }
        if (err || !doc.at_end()) return 1;
    }
    std::printf("iters=%d objs=%" PRIu64 " arrs=%" PRIu64 " keys=%" PRIu64 " strs=%" PRIu64
                " nums=%" PRIu64 " trues=%" PRIu64 " falses=%" PRIu64 " nulls=%" PRIu64
                " key_bytes=%" PRIu64 " str_bytes=%" PRIu64
                " key_hash=%016" PRIx64 " str_hash=%016" PRIx64 " num_bits_sum=%016" PRIx64 "\n",
                iters, st.objs, st.arrs, st.keys, st.strs, st.nums, st.trues, st.falses, st.nulls,
                st.key_bytes, st.str_bytes, st.key_hash, st.str_hash, st.num_bits);
    return 0;
}
