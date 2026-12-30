#include "vpx_audio_resample.h"

#include <cmath>
#include <cstdio>
#include <cstring>
#include <vector>

extern "C" {
#include "libavfilter/buffersink.h"
#include "libavfilter/buffersrc.h"
#include "libavutil/samplefmt.h"
}

static int g_checks = 0;
static int g_failures = 0;

static void check(bool p_ok, const char *p_label) {
	g_checks++;
	if (!p_ok) {
		g_failures++;
		std::fprintf(stderr, "FAIL: %s\n", p_label);
	} else {
		std::printf("PASS: %s\n", p_label);
	}
}

static AVFrame *make_tone_frame(AVSampleFormat p_fmt, int p_rate, const AVChannelLayout &p_layout, int p_samples, double p_phase_start) {
	AVFrame *frame = av_frame_alloc();
	frame->format = p_fmt;
	frame->sample_rate = p_rate;
	frame->nb_samples = p_samples;
	av_channel_layout_copy(&frame->ch_layout, &p_layout);
	av_frame_get_buffer(frame, 0);
	const int ch = p_layout.nb_channels;
	for (int i = 0; i < p_samples; i++) {
		const double v = 0.25 * std::sin(p_phase_start + 2.0 * M_PI * 1000.0 * i / p_rate);
		for (int c = 0; c < ch; c++) {
			if (p_fmt == AV_SAMPLE_FMT_FLTP) {
				reinterpret_cast<float *>(frame->data[c])[i] = (float)v;
			} else if (p_fmt == AV_SAMPLE_FMT_FLT) {
				reinterpret_cast<float *>(frame->data[0])[i * ch + c] = (float)v;
			} else if (p_fmt == AV_SAMPLE_FMT_S16P) {
				reinterpret_cast<int16_t *>(frame->data[c])[i] = (int16_t)std::lround(v * 32767.0);
			}
		}
	}
	return frame;
}

static bool test_resolve_rate() {
	check(vpx_resolve_output_sample_rate(0, false) == 48000, "worker fallback rate for 0 is 48000");
	check(vpx_resolve_output_sample_rate(44100, false) == 44100, "worker fallback keeps 44100");
	check(vpx_resolve_output_sample_rate(192000, false) == 96000, "worker fallback caps 192000 to 96000");
	check(vpx_resolve_output_sample_rate(4000, false) == 8000, "worker fallback clamps low rate to 8000");
	return g_failures == 0;
}

static bool test_mid_stream_switches() {
	AVChannelLayout stereo = {};
	AVChannelLayout sur51 = {};
	av_channel_layout_default(&stereo, 2);
	av_channel_layout_default(&sur51, 6);
	AVChannelLayout out_layout = {};
	av_channel_layout_copy(&out_layout, &stereo);
	const int out_rate = 48000;

	SwrContext *swr = nullptr;
	AVChannelLayout in_layout = {};
	int in_fmt = -1;
	int in_rate = 0;
	double tail_msec = -1.0;

	std::vector<double> emitted_ts;
	int64_t emitted_samples = 0;
	bool finite_ok = true;
	const auto emit = [&](const float *p_samples, int p_count, double p_ts) {
		emitted_ts.push_back(p_ts);
		emitted_samples += p_count;
		for (int i = 0; i < p_count * out_layout.nb_channels; i++) {
			if (!std::isfinite(p_samples[i])) {
				finite_ok = false;
			}
		}
	};

	struct Step {
		AVSampleFormat fmt;
		int rate;
		const AVChannelLayout *layout;
		int count;
	};
	const Step steps[] = {
		{ AV_SAMPLE_FMT_FLTP, 44100, &stereo, 1024 },
		{ AV_SAMPLE_FMT_FLTP, 44100, &stereo, 1024 },
		{ AV_SAMPLE_FMT_S16P, 48000, &stereo, 1024 },
		{ AV_SAMPLE_FMT_FLT, 96000, &stereo, 2048 },
		{ AV_SAMPLE_FMT_FLTP, 22050, &stereo, 512 },
		{ AV_SAMPLE_FMT_FLTP, 44100, &sur51, 1024 },
		{ AV_SAMPLE_FMT_FLTP, 44100, &sur51, 1024 },
		{ AV_SAMPLE_FMT_FLTP, 48000, &stereo, 1024 },
	};

	double clock_msec = 0.0;
	double phase = 0.0;
	int64_t expected_total = 0;
	for (const Step &st : steps) {
		const double prev_clock = clock_msec;
		const double frame_time = clock_msec;
		const double frame_dur = st.count * 1000.0 / st.rate;
		clock_msec = frame_time + frame_dur;
		expected_total += (int64_t)std::llround(frame_dur * out_rate / 1000.0);

		if (av_channel_layout_compare(&out_layout, st.layout) != 0) {
			if (swr != nullptr) {
				double dc = (tail_msec >= 0.0 && tail_msec <= prev_clock) ? tail_msec : prev_clock;
				vpx_drain_audio_tail(swr, out_layout, out_rate, nullptr, false, dc, emit);
				swr_free(&swr);
				av_channel_layout_uninit(&in_layout);
				in_fmt = -1;
				in_rate = 0;
				tail_msec = -1.0;
			}
			av_channel_layout_uninit(&out_layout);
			av_channel_layout_copy(&out_layout, st.layout);
		}
		AVFrame *frame = make_tone_frame(st.fmt, st.rate, *st.layout, st.count, phase);
		phase += 2.0 * M_PI * 1000.0 * st.count / st.rate;
		check(vpx_prepare_swr(swr, in_layout, in_fmt, in_rate, tail_msec, out_layout, out_rate, frame, AV_SAMPLE_FMT_FLT, true, nullptr, prev_clock, emit), "prepare_swr succeeds on switch");
		std::vector<float> buf;
		vpx_convert_audio_frame(swr, frame, out_layout.nb_channels,
				[&](int p_cap) { buf.resize((size_t)p_cap * (size_t)out_layout.nb_channels); return reinterpret_cast<uint8_t *>(buf.data()); },
				[&](int p_got) { tail_msec = frame_time + p_got * 1000.0 / out_rate; emit(buf.data(), p_got, frame_time); });
		av_frame_free(&frame);
	}
	vpx_drain_audio_tail(swr, out_layout, out_rate, nullptr, true, clock_msec, emit);
	swr_free(&swr);
	av_channel_layout_uninit(&in_layout);
	av_channel_layout_uninit(&out_layout);
	av_channel_layout_uninit(&stereo);
	av_channel_layout_uninit(&sur51);

	bool monotonic = !emitted_ts.empty();
	for (size_t i = 1; i < emitted_ts.size(); i++) {
		if (emitted_ts[i] < emitted_ts[i - 1] - 1e-6) {
			monotonic = false;
			std::fprintf(stderr, "non-monotonic ts[%zu]=%.4f < ts[%zu]=%.4f\n", i, emitted_ts[i], i - 1, emitted_ts[i - 1]);
			break;
		}
	}
	check(finite_ok, "mid-stream switches emit only finite samples");
	check(monotonic, "mid-stream drain and frame timestamps are monotonically non-decreasing");
	check(std::llabs(emitted_samples - expected_total) <= 256, "EOF + mid-stream drains preserve total sample count");
	return g_failures == 0;
}

static bool test_tempo_drain_guard() {
	AVChannelLayout stereo = {};
	av_channel_layout_default(&stereo, 2);
	const int out_rate = 48000;
	AVFilterGraph *graph = nullptr;
	AVFilterContext *src = nullptr;
	AVFilterContext *sink = nullptr;
	AVFrame *tframe = nullptr;
	const int proc = vpx_build_tempo_graph(graph, src, sink, tframe, stereo, out_rate, 1.25, 0, 1, false);
	check(proc == 1 && graph != nullptr, "tempo graph builds cleanly with atempo fallback");

	SwrContext *swr = nullptr;
	AVChannelLayout in_layout = {};
	int in_fmt = -1;
	int in_rate = 0;
	double tail_msec = -1.0;
	int64_t samples_in = 0;
	int64_t samples_out = 0;
	double base_msec = -1.0;
	double clock_msec = 200.0;
	int64_t got_samples = 0;
	double min_ts = 1e9;
	bool prev_ok = true;
	double last_ts = -1.0;
	const auto emit = [&](const float *p_samples, int p_count, double p_ts) {
		(void)p_samples;
		got_samples += p_count;
		if (p_ts < min_ts) min_ts = p_ts;
		if (p_ts < last_ts - 1e-6) prev_ok = false;
		last_ts = p_ts;
	};
	VpxTempoState ts = { src, sink, tframe, &samples_in, &samples_out, &base_msec, 1.25 };
	AVFrame *in_frame = make_tone_frame(AV_SAMPLE_FMT_FLTP, 44100, stereo, 1024, 0.0);
	AVFrame *swr_frame = nullptr;
	AVFrame *conv = vpx_ensure_frame_audio_format(swr, swr_frame, in_layout, in_fmt, in_rate, tail_msec, stereo, out_rate, in_frame, AV_SAMPLE_FMT_FLT, true, &ts, clock_msec, emit);
	check(conv != nullptr, "ensure_frame_audio_format converts 44.1k FLTP -> 48k FLT");
	if (conv != nullptr && conv->nb_samples > 0) {
		conv->pts = samples_in;
		samples_in += conv->nb_samples;
		check(av_buffersrc_add_frame_flags(src, conv, AV_BUFFERSRC_FLAG_KEEP_REF) >= 0, "feed converted frame into tempo graph");
		while (av_buffersink_get_frame(sink, tframe) >= 0) {
			const double out_time = (base_msec >= 0.0 ? base_msec : clock_msec) + samples_out * 1.25 * 1000.0 / out_rate;
			emit((const float *)tframe->data[0], tframe->nb_samples, out_time);
			samples_out += tframe->nb_samples;
			av_frame_unref(tframe);
		}
	}
	vpx_drain_audio_tail(swr, stereo, out_rate, &ts, true, clock_msec, emit);
	check(got_samples > 0, "tempo EOF drain emits buffered samples");
	check(min_ts >= 0.0, "tempo drain guards negative base_msec");
	check(prev_ok, "tempo drain timestamps are monotonic");
	av_frame_free(&in_frame);
	av_frame_free(&swr_frame);
	avfilter_graph_free(&graph);
	av_frame_free(&tframe);
	swr_free(&swr);
	av_channel_layout_uninit(&in_layout);
	av_channel_layout_uninit(&stereo);
	return g_failures == 0;
}

static bool test_tempo_negative_fallback_and_switches() {
	AVChannelLayout stereo = {};
	av_channel_layout_default(&stereo, 2);
	const int out_rate = 48000;
	AVFilterGraph *graph = nullptr;
	AVFilterContext *src = nullptr;
	AVFilterContext *sink = nullptr;
	AVFrame *tframe = nullptr;
	check(vpx_build_tempo_graph(graph, src, sink, tframe, stereo, out_rate, 1.25, 0, 1, false) == 1 && graph != nullptr, "tempo switch graph builds cleanly");
	SwrContext *swr = nullptr;
	AVChannelLayout in_layout = {};
	int in_fmt = -1;
	int in_rate = 0;
	double tail_msec = -1.0;
	int64_t samples_in = 0;
	int64_t samples_out = 0;
	double base_msec = -1.0;
	int64_t got_samples = 0;
	double min_ts = 1e9;
	double last_ts = -1.0;
	bool mono_ok = true;
	const auto emit = [&](const float *p_samples, int p_count, double p_ts) {
		(void)p_samples;
		got_samples += p_count;
		if (p_ts < min_ts) min_ts = p_ts;
		if (p_ts < last_ts - 1e-6) mono_ok = false;
		last_ts = p_ts;
	};
	VpxTempoState ts = { src, sink, tframe, &samples_in, &samples_out, &base_msec, 1.25 };
	AVFrame *f1 = make_tone_frame(AV_SAMPLE_FMT_FLTP, 44100, stereo, 1024, 0.0);
	AVFrame *swr_frame = nullptr;
	AVFrame *c1 = vpx_ensure_frame_audio_format(swr, swr_frame, in_layout, in_fmt, in_rate, tail_msec, stereo, out_rate, f1, AV_SAMPLE_FMT_FLT, true, &ts, -50.0, emit);
	check(c1 != nullptr, "tempo switch converts first 44.1k FLTP frame");
	if (c1 != nullptr) {
		c1->pts = samples_in;
		samples_in += c1->nb_samples;
		check(av_buffersrc_add_frame_flags(src, c1, AV_BUFFERSRC_FLAG_KEEP_REF) >= 0, "tempo switch feeds first frame");
	}
	AVFrame *f2 = make_tone_frame(AV_SAMPLE_FMT_S16P, 96000, stereo, 2048, 0.5);
	AVFrame *c2 = vpx_ensure_frame_audio_format(swr, swr_frame, in_layout, in_fmt, in_rate, tail_msec, stereo, out_rate, f2, AV_SAMPLE_FMT_FLT, true, &ts, -50.0, emit);
	check(c2 != nullptr && graph != nullptr && src != nullptr && sink != nullptr, "tempo graph stays alive across sample_rate/format switch");
	if (c2 != nullptr) {
		c2->pts = samples_in;
		samples_in += c2->nb_samples;
		check(av_buffersrc_add_frame_flags(src, c2, AV_BUFFERSRC_FLAG_KEEP_REF) >= 0, "tempo switch feeds second frame");
	}
	double neg_clock = -50.0;
	vpx_drain_audio_tail(swr, stereo, out_rate, &ts, true, neg_clock, emit);
	check(got_samples > 0 && base_msec >= 0.0 && min_ts >= 0.0 && mono_ok, "negative fallback clamps base_msec and timestamps to >= 0");
	av_frame_free(&f1);
	av_frame_free(&f2);
	av_frame_free(&swr_frame);
	avfilter_graph_free(&graph);
	av_frame_free(&tframe);
	swr_free(&swr);
	av_channel_layout_uninit(&in_layout);

	AVFilterGraph *g2 = nullptr;
	AVFilterContext *s2 = nullptr;
	AVFilterContext *k2 = nullptr;
	AVFrame *tf2 = nullptr;
	check(vpx_build_tempo_graph(g2, s2, k2, tf2, stereo, out_rate, 1.25, 0, 1, false) == 1 && g2 != nullptr, "tempo null-swr ch_layout graph builds cleanly");
	int64_t in2 = 0;
	int64_t out2 = 0;
	double base2 = 0.0;
	int64_t got2 = 0;
	double last2 = -1.0;
	bool mono2 = true;
	const auto emit2 = [&](const float *p_samples, int p_count, double p_ts) {
		(void)p_samples;
		got2 += p_count;
		if (p_ts < last2 - 1e-6) mono2 = false;
		last2 = p_ts;
	};
	VpxTempoState ts2 = { s2, k2, tf2, &in2, &out2, &base2, 1.25 };
	AVFrame *flt = make_tone_frame(AV_SAMPLE_FMT_FLT, 48000, stereo, 2048, 0.0);
	flt->pts = in2;
	in2 += flt->nb_samples;
	check(av_buffersrc_add_frame_flags(s2, flt, AV_BUFFERSRC_FLAG_KEEP_REF) >= 0, "feed 48k FLT directly with swr==nullptr");
	double dc2 = flt->nb_samples * 1000.0 / out_rate;
	vpx_drain_audio_tail(nullptr, stereo, out_rate, &ts2, true, dc2, emit2);
	check(got2 > 0 && mono2, "null-swr ch_layout tempo drain emits buffered samples monotonically");
	av_frame_free(&flt);
	avfilter_graph_free(&g2);
	av_frame_free(&tf2);
	av_channel_layout_uninit(&stereo);
	return g_failures == 0;
}

int main() {
	test_resolve_rate();
	test_mid_stream_switches();
	test_tempo_drain_guard();
	test_tempo_negative_fallback_and_switches();
	std::printf("RESULT: test_resample checks=%d failures=%d\n", g_checks, g_failures);
	return g_failures ? 1 : 0;
}
