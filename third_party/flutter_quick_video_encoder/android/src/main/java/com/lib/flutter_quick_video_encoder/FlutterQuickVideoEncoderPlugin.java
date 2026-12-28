package com.lib.flutter_quick_video_encoder;

import android.media.Image;
import android.media.MediaCodec;
import android.media.MediaCodecInfo;
import android.media.MediaCodecList;
import android.media.MediaFormat;
import android.media.MediaMuxer;
import android.util.Log;

import java.nio.ByteBuffer;
import java.io.PrintWriter;
import java.io.StringWriter;
import java.util.concurrent.BlockingQueue;
import java.util.concurrent.ConcurrentLinkedQueue;
import java.util.concurrent.TimeUnit;
import java.util.concurrent.LinkedBlockingQueue;
import java.util.concurrent.CompletableFuture;
import java.util.LinkedList;
import java.util.Queue;

import io.flutter.embedding.engine.plugins.FlutterPlugin;
import io.flutter.plugin.common.BinaryMessenger;
import io.flutter.plugin.common.MethodCall;
import io.flutter.plugin.common.MethodChannel;
import io.flutter.plugin.common.StandardMethodCodec;

class InputData {
    enum DataType { VIDEO, AUDIO, STOP }
    public DataType type;
    public byte[] data;

    public InputData(DataType type, byte[] data) {
        this.type = type;
        this.data = data;
    }
}

class EncodedData {
    public ByteBuffer byteBuffer;
    public MediaCodec.BufferInfo bufferInfo;

    public EncodedData(ByteBuffer byteBuffer, MediaCodec.BufferInfo bufferInfo) {
        this.byteBuffer = byteBuffer;
        this.bufferInfo = bufferInfo;
    }
}

public class FlutterQuickVideoEncoderPlugin implements
    FlutterPlugin,
    MethodChannel.MethodCallHandler
{
    private static final String TAG = "[FQVE-Android]";
    private static final String CHANNEL_NAME = "flutter_quick_video_encoder/methods";

    private MethodChannel mMethodChannel;
    private int mWidth;
    private int mHeight;
    private int mFps;
    private boolean mMuxerStarted;
    private MediaCodec mVideoEncoder;
    private MediaCodec mAudioEncoder;
    private MediaMuxer mMediaMuxer;
    private int mVideoFrameIdx;
    private int mAudioFrameIdx;
    private int mVideoTrackIndex;
    private int mAudioTrackIndex;
    private int mTrackCount;
    private int mAudioChannels;
    private Queue<EncodedData> videoQueue = new LinkedList<>();
    private Queue<EncodedData> audioQueue = new LinkedList<>();

    // input queue for video, audio, and stop signals
    private final BlockingQueue<InputData> inputQueue = new LinkedBlockingQueue<>(5);
    // A buffer is owned by the producer until queued, then by the encoder
    // until its contents have been copied into MediaCodec's input image.
    private final Queue<byte[]> freeYuvBuffers = new ConcurrentLinkedQueue<>();

    // signal encoding success or error
    private CompletableFuture<Void> processingResult;

    private Thread processingThread;

    @Override
    public void onAttachedToEngine(FlutterPluginBinding binding) {
        BinaryMessenger messenger = binding.getBinaryMessenger();
        mMethodChannel = new MethodChannel(
            messenger, CHANNEL_NAME, StandardMethodCodec.INSTANCE,
            messenger.makeBackgroundTaskQueue()
        );
        mMethodChannel.setMethodCallHandler(this);
    }

    @Override
    public void onDetachedFromEngine(FlutterPluginBinding binding) {
        mMethodChannel.setMethodCallHandler(null);
    }

    @Override
    public void onMethodCall(MethodCall call, MethodChannel.Result result) {
        try{
            switch (call.method) {
                case "setLogLevel":
                {
                    result.success(null);
                    break;
                }
                case "setup":
                {
                    stopProcessingThread();
                    // Clear queues only after the previous writer has stopped.
                    inputQueue.clear();
                    freeYuvBuffers.clear();
                    videoQueue.clear();
                    audioQueue.clear();

                    // Extract parameters
                    int width =         call.argument("width");
                    int height =        call.argument("height");
                    int fps =           call.argument("fps");
                    int videoBitrate =  call.argument("videoBitrate");
                    int audioChannels = call.argument("audioChannels");
                    int audioBitrate =  call.argument("audioBitrate");
                    int sampleRate =    call.argument("sampleRate");
                    String filepath =   call.argument("filepath");

                    // save
                    mFps = fps;
                    mHeight = height;
                    mWidth = width;
                    mAudioChannels = audioChannels;

                    // reset
                    mVideoFrameIdx = 0;
                    mAudioFrameIdx = 0;
                    mMuxerStarted = false;
                    mTrackCount = 0;

                    // Initialize the MediaMuxer
                    Log.i(TAG, "calling new MediaMuxer()");
                    mMediaMuxer = new MediaMuxer(filepath, MediaMuxer.OutputFormat.MUXER_OUTPUT_MPEG_4);

                    // setup video?
                    if (width != 0 && height != 0) {

                        // color format
                        int colorFormat = getColorFormat();
                        if (isColorFormatSupported("video/avc", colorFormat) == false) {
                            result.error("UnsupportedColorFormat", "COLOR_FormatYUV420Flexible is not supported", null);
                            return;
                        }
                            
                        // Video format
                        Log.i(TAG, "calling MediaFormat.createVideoFormat()");
                        MediaFormat videoFormat = MediaFormat.createVideoFormat("video/avc", width, height);
                        videoFormat.setInteger(MediaFormat.KEY_BIT_RATE, videoBitrate);
                        videoFormat.setInteger(MediaFormat.KEY_FRAME_RATE, fps);
                        videoFormat.setInteger(MediaFormat.KEY_COLOR_FORMAT, colorFormat);
                        videoFormat.setInteger(MediaFormat.KEY_I_FRAME_INTERVAL, 1);
                        //videoFormat.setInteger(MediaFormat.KEY_LATENCY, 1);

                        
                        // Video encoder
                        mVideoEncoder = MediaCodec.createEncoderByType("video/avc");
                        Log.i(TAG, "calling mVideoEncoder.configure()");
                        mVideoEncoder.configure(videoFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);

                        // start
                        try {
                            Log.i(TAG, "calling mVideoEncoder.start()");
                            mVideoEncoder.start();
                        } catch (Exception e) {
                            result.error("Hardware", "Could not start video encoder. Check logs.", null);
                            return;
                        }
                    }

                    // setup audio?
                    if (audioChannels != 0 && sampleRate != 0) {

                        // check audio support
                        int audioProfile = MediaCodecInfo.CodecProfileLevel.AACObjectLC;
                        if (!isAudioFormatSupported(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, audioProfile)) {
                            result.error("UnsupportedAudioFormat", "AAC audio is not supported", null);
                            return;
                        }

                        // Audio format
                        Log.i(TAG, "calling MediaFormat.createAudioFormat()");
                        MediaFormat audioFormat = MediaFormat.createAudioFormat(MediaFormat.MIMETYPE_AUDIO_AAC, sampleRate, audioChannels);
                        audioFormat.setInteger(MediaFormat.KEY_BIT_RATE, audioBitrate);
                        audioFormat.setInteger(MediaFormat.KEY_AAC_PROFILE, audioProfile);

                        // Audio encoder
                        mAudioEncoder = MediaCodec.createEncoderByType(MediaFormat.MIMETYPE_AUDIO_AAC);
                        Log.i(TAG, "calling mAudioEncoder.configure()");
                        mAudioEncoder.configure(audioFormat, null, null, MediaCodec.CONFIGURE_FLAG_ENCODE);

                        // start
                        try {
                            Log.i(TAG, "calling mAudioEncoder.start()");
                            mAudioEncoder.start();
                        } catch (Exception e) {
                            result.error("Hardware", "Could not start audio encoder. Check logs.", null);
                            return;
                        }
                    }

                    // Start thread
                    startProcessingThread();

                    // success
                    result.success(null);

                    break;
                }
                case "appendVideoFrame":
                {
                    // if processing error, throw exception
                    if (processingResult.isDone()) {
                        processingResult.get();
                    }

                    byte[] rawRgba = call.argument("rawRgba");

                    if (rawRgba == null || rawRgba.length != mWidth * mHeight * 4) {
                        result.error("InvalidFrame", "Unexpected RGBA frame size", null);
                        return;
                    }
                    // Convert on the serial background channel while the writer
                    // feeds the previous frame to the codec.
                    byte[] yuv420 = rgbaToYuv420Planar(rawRgba, mWidth, mHeight);

                    // Create InputData
                    InputData inputData = new InputData(InputData.DataType.VIDEO, yuv420);

                    // Put InputData into inputQueue (blocks if full)
                    enqueue(inputData);

                    // Return immediately
                    result.success(null);
                    break;
                }
                case "appendAudioFrame":
                {
                    // if processing error, throw exception
                    if (processingResult.isDone()) {
                        processingResult.get();
                    }

                    byte[] rawPcmArray = call.argument("rawPcm");

                    // Create InputData
                    InputData inputData = new InputData(InputData.DataType.AUDIO, rawPcmArray);

                    // Put InputData into inputQueue (blocks if full)
                    enqueue(inputData);

                    // Return immediately
                    result.success(null);
                    break;
                }
                case "finish":
                {
                    // if processing error, throw exception
                    if (processingResult.isDone()) {
                        processingResult.get();
                    }

                    // Send STOP signal
                    enqueue(new InputData(InputData.DataType.STOP, null));

                    // Wait for processingResult to complete
                    processingResult.get();

                    result.success(null);
                    break;
                }
                default:
                    result.notImplemented();
                    break;
            }
        } catch (Exception e) {
            StringWriter sw = new StringWriter();
            PrintWriter pw = new PrintWriter(sw);
            e.printStackTrace(pw);
            String stackTrace = sw.toString();
            result.error("androidException", e.toString(), stackTrace);
            return;
        }
    }

    private void enqueue(InputData data) throws Exception {
        while (!inputQueue.offer(data, 50, TimeUnit.MILLISECONDS)) {
            if (processingResult.isDone()) processingResult.get();
        }
    }

    private void stopProcessingThread() throws InterruptedException {
        if (processingThread != null && processingThread.isAlive()) {
            inputQueue.put(new InputData(InputData.DataType.STOP, null));
            processingThread.join(); 
        }
    }

    private void startProcessingThread() {
        processingResult = new CompletableFuture<>();
        processingThread = new Thread(() -> {
            try {
                while (true) {
                    InputData inputData = inputQueue.take(); // Blocks if queue is empty
                    if (inputData.type == InputData.DataType.STOP) {
                        // Finish processing
                        break;
                    } else if (inputData.type == InputData.DataType.VIDEO) {
                        byte[] yuv420 = inputData.data;
                        feedVideoEncoder(yuv420);
                        freeYuvBuffers.offer(yuv420);
                        drainEncoder(mVideoEncoder, false);
                    } else if (inputData.type == InputData.DataType.AUDIO) {
                        byte[] rawPcmArray = inputData.data;
                        feedAudioEncoder(rawPcmArray);
                        drainEncoder(mAudioEncoder, false);
                    }
                }
                // Finalize encoders
                if (mVideoEncoder != null) {
                    drainEncoder(mVideoEncoder, true);
                    mVideoEncoder.stop();
                    mVideoEncoder.release();
                    mVideoEncoder = null;
                }
                if (mAudioEncoder != null) {
                    drainEncoder(mAudioEncoder, true);
                    mAudioEncoder.stop();
                    mAudioEncoder.release();
                    mAudioEncoder = null;
                }
                if (mMediaMuxer != null) {
                    if (mMuxerStarted) {
                        mMediaMuxer.stop();
                    }
                    mMediaMuxer.release();
                    mMediaMuxer = null;
                }

                freeYuvBuffers.clear();
                // Complete successfully
                processingResult.complete(null);

            } catch (Exception e) {
                Log.e(TAG, "Error in processing thread", e);
                processingResult.completeExceptionally(e);
                inputQueue.clear();  // release input threads
                freeYuvBuffers.clear();
            }
        });
        processingThread.start();
    }

    private void feedVideoEncoder(byte[] yuv420) throws Exception {
        // Calculate presentation time
        long presentationTime = mVideoFrameIdx * 1000000L / mFps;

        // Dequeue input buffer
        int inIdx = mVideoEncoder.dequeueInputBuffer(-1);
        if (inIdx >= 0) {
            // Get buffer size
            ByteBuffer buffer = mVideoEncoder.getInputBuffer(inIdx);
            int size = buffer.capacity();

            // Get input image
            Image image = mVideoEncoder.getInputImage(inIdx);

            // Fill image with YUV data
            fillImage(image, yuv420, mWidth, mHeight);

            // Queue input buffer
            mVideoEncoder.queueInputBuffer(inIdx, 0, size, presentationTime, 0);
        }

        // Increment frame index
        mVideoFrameIdx++;
    }

    private void feedAudioEncoder(byte[] rawPcmArray) throws Exception {
        int offset = 0;
        while (offset < rawPcmArray.length) {
            int inIdx = mAudioEncoder.dequeueInputBuffer(-1);
            if (inIdx >= 0) {
                ByteBuffer buf = mAudioEncoder.getInputBuffer(inIdx);
                buf.clear();

                // Push as many bytes as the encoder allows
                int remaining = buf.remaining();
                int toWrite = Math.min(rawPcmArray.length - offset, remaining);
                buf.put(rawPcmArray, offset, toWrite);

                // Calculate presentation time
                long beginTime = mAudioFrameIdx * 1000000L / mFps;
                long duration = 1000000L / mFps;
                long presentationTime = beginTime + (duration * offset / rawPcmArray.length);

                // queue
                mAudioEncoder.queueInputBuffer(inIdx, 0, toWrite, presentationTime, 0);

                offset += toWrite;
            }
        }

        // Increment frame index
        mAudioFrameIdx++;
    }

    private boolean isColorFormatSupported(String mimeType, int desiredColorFormat) {
        MediaCodecInfo codecInfo = getCodecInfo(mimeType);
        if (codecInfo == null) {
            return false;
        }

        MediaCodecInfo.CodecCapabilities capabilities = codecInfo.getCapabilitiesForType(mimeType);
        for (int colorFormat : capabilities.colorFormats) {
            if (colorFormat == desiredColorFormat) {
                return true;
            }
        }

        return false;
    }

    private boolean isAudioFormatSupported(String mimeType, int sampleRate, int profile) {
        MediaCodecInfo codecInfo = getCodecInfo(mimeType);
        if (codecInfo == null) {
            return false;
        }

        MediaCodecInfo.CodecCapabilities capabilities = codecInfo.getCapabilitiesForType(mimeType);

        // Check if sample rate is supported
        boolean isSampleRateSupported = false;
        for (int rate : capabilities.getAudioCapabilities().getSupportedSampleRates()) {
            if (rate == sampleRate) {
                isSampleRateSupported = true;
                break;
            }
        }

        // Check if profile is supported
        boolean isProfileSupported = (capabilities.profileLevels != null);
        for (MediaCodecInfo.CodecProfileLevel level : capabilities.profileLevels) {
            if (level.profile == profile) {
                isProfileSupported = true;
                break;
            }
        }

        return isSampleRateSupported && isProfileSupported;
    }

    private MediaCodecInfo getCodecInfo(String mimeType) {
        MediaCodecList codecList = new MediaCodecList(MediaCodecList.ALL_CODECS);
        for (MediaCodecInfo codecInfo : codecList.getCodecInfos()) {
            if (!codecInfo.isEncoder()) {
                continue;
            }
            String[] types = codecInfo.getSupportedTypes();
            for (String type : types) {
                if (type.equalsIgnoreCase(mimeType)) {
                    return codecInfo;
                }
            }
        }
        return null;
    }

    private byte[] rgbaToYuv420Planar(byte[] rgba, int width, int height) {
        final int frameSize = width * height;
        final int quarter = frameSize / 4;
        if ((width & 1) != 0 || (height & 1) != 0) {
            return rgbaToYuv420PlanarSlow(rgba, width, height);
        }
        byte[] yuv420 = freeYuvBuffers.poll();
        if (yuv420 == null) yuv420 = new byte[frameSize + quarter * 2];

        int uIndex = frameSize;
        int vIndex = frameSize + quarter;
        final int rowBytes = width * 4;
        for (int j = 0; j < height; j += 2) {
            final int topRow = j * rowBytes;
            final int bottomRow = topRow + rowBytes;
            final int topY = j * width;
            final int bottomY = topY + width;
            for (int i = 0; i < width; i += 2) {
                final int p00 = topRow + (i << 2);
                final int p01 = p00 + 4;
                final int p10 = bottomRow + (i << 2);
                final int p11 = p10 + 4;
                final int y00 = topY + i;

                int r = rgba[p00] & 0xFF;
                int g = rgba[p00 + 1] & 0xFF;
                int b = rgba[p00 + 2] & 0xFF;
                yuv420[y00] = (byte) (((66 * r + 129 * g + 25 * b + 128) >> 8) + 16);
                yuv420[uIndex++] = (byte) (((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128);
                yuv420[vIndex++] = (byte) (((112 * r - 94 * g - 18 * b + 128) >> 8) + 128);

                r = rgba[p01] & 0xFF;
                g = rgba[p01 + 1] & 0xFF;
                b = rgba[p01 + 2] & 0xFF;
                yuv420[y00 + 1] = (byte) (((66 * r + 129 * g + 25 * b + 128) >> 8) + 16);

                r = rgba[p10] & 0xFF;
                g = rgba[p10 + 1] & 0xFF;
                b = rgba[p10 + 2] & 0xFF;
                yuv420[bottomY + i] = (byte) (((66 * r + 129 * g + 25 * b + 128) >> 8) + 16);

                r = rgba[p11] & 0xFF;
                g = rgba[p11 + 1] & 0xFF;
                b = rgba[p11 + 2] & 0xFF;
                yuv420[y00 + width + 1] = (byte) (((66 * r + 129 * g + 25 * b + 128) >> 8) + 16);
            }
        }
        return yuv420;
    }

    private byte[] rgbaToYuv420PlanarSlow(byte[] rgba, int width, int height) {
        final int frameSize = width * height;
        int yIndex = 0;
        int uIndex = frameSize;
        int vIndex = frameSize + (frameSize / 4);
        byte[] yuv420 = new byte[width * height * 3 / 2];
        for (int j = 0; j < height; j++) {
            for (int i = 0; i < width; i++) {
                int r = rgba[j * width * 4 + i * 4] & 0xFF;
                int g = rgba[j * width * 4 + i * 4 + 1] & 0xFF;
                int b = rgba[j * width * 4 + i * 4 + 2] & 0xFF;
                int y = ((66 * r + 129 * g + 25 * b + 128) >> 8) + 16;
                int u = ((-38 * r - 74 * g + 112 * b + 128) >> 8) + 128;
                int v = ((112 * r - 94 * g - 18 * b + 128) >> 8) + 128;
                yuv420[yIndex++] = (byte) Math.max(0, Math.min(255, y));
                if (j % 2 == 0 && i % 2 == 0) {
                    yuv420[uIndex++] = (byte) Math.max(0, Math.min(255, u));
                    yuv420[vIndex++] = (byte) Math.max(0, Math.min(255, v));
                }
            }
        }
        return yuv420;
    }

    private void fillPlane(
        ByteBuffer buffer,
        byte[] yuv420,
        int offset,
        int planeWidth,
        int planeHeight,
        int rowStride,
        int pixelStride
    ) {
        if (pixelStride == 1) {
            if (rowStride == planeWidth) {
                buffer.position(0);
                buffer.put(yuv420, offset, planeWidth * planeHeight);
                return;
            }
            for (int row = 0; row < planeHeight; row++) {
                buffer.position(row * rowStride);
                buffer.put(yuv420, offset, planeWidth);
                offset += planeWidth;
            }
            return;
        }
        for (int row = 0; row < planeHeight; row++) {
            int rowPosition = row * rowStride;
            for (int col = 0; col < planeWidth; col++) {
                buffer.put(rowPosition + col * pixelStride, yuv420[offset++]);
            }
        }
    }

    private void fillImage(Image image, byte[] yuv420, int width, int height) {
        Image.Plane[] planes = image.getPlanes();
        int frameSize = width * height;
        int quarter = frameSize / 4;
        fillPlane(
            planes[0].getBuffer(),
            yuv420,
            0,
            width,
            height,
            planes[0].getRowStride(),
            planes[0].getPixelStride()
        );
        fillPlane(
            planes[1].getBuffer(),
            yuv420,
            frameSize,
            width / 2,
            height / 2,
            planes[1].getRowStride(),
            planes[1].getPixelStride()
        );
        fillPlane(
            planes[2].getBuffer(),
            yuv420,
            frameSize + quarter,
            width / 2,
            height / 2,
            planes[2].getRowStride(),
            planes[2].getPixelStride()
        );
    }

    private int getColorFormat() {
        return MediaCodecInfo.CodecCapabilities.COLOR_FormatYUV420Flexible;
    }

    private void signalEndOfStream(MediaCodec encoder) {
        try {
            int inputBufferIndex = encoder.dequeueInputBuffer(-1);
            if (inputBufferIndex >= 0) {
                // No data, but signal end of stream through the buffer flag.
                encoder.queueInputBuffer(inputBufferIndex, 0, 0, 0, MediaCodec.BUFFER_FLAG_END_OF_STREAM);
            }
        } catch (Exception e) {
            Log.e(TAG, "Error signaling end of stream: ", e);
            // Handle error
        }
    }

    private int expectedTrackCount() {
        if (mAudioChannels > 0 && mWidth > 0) {
            return 2;
        } else {
            return 1;
        }
    }

    private void processQueues() {
        for (int i = 0; i < 2; i++) {
            Queue<EncodedData> queue = i == 0 ? videoQueue : audioQueue;
            int trackIndex = i == 0 ? mVideoTrackIndex : mAudioTrackIndex;
            while (!queue.isEmpty()) {
                EncodedData data = queue.poll(); // Retrieve and remove the head of the queue
                ByteBuffer byteBuffer = data.byteBuffer;
                MediaCodec.BufferInfo bufferInfo = data.bufferInfo;

                byteBuffer.position(bufferInfo.offset);
                byteBuffer.limit(bufferInfo.offset + bufferInfo.size);
                mMediaMuxer.writeSampleData(trackIndex, byteBuffer, bufferInfo); // Write data to the MediaMuxer
            }
        }
    }

    /**
     * Extracts all pending data from the specified encoder & feed it to the muxer.
     *
     * @param encoder The MediaCodec encoder to drain.
     * @param trackIndex The muxer track index associated with this encoder.
     * @param endOfStream If true, signals end-of-stream to the encoder.
     */
    private void drainEncoder(MediaCodec encoder, boolean endOfStream) {
        final int TIMEOUT_USEC = endOfStream ? 10000 : 0;
        if (endOfStream) {
            signalEndOfStream(encoder);
        }

        MediaCodec.BufferInfo bufferInfo = new MediaCodec.BufferInfo();

        while (true) {
            int encoderStatus = encoder.dequeueOutputBuffer(bufferInfo, TIMEOUT_USEC);

            if (encoderStatus == MediaCodec.INFO_TRY_AGAIN_LATER)
            {
                if (!endOfStream) {
                    break; // Exit the loop if not EOS
                }
            } 
            else if (encoderStatus == MediaCodec.INFO_OUTPUT_FORMAT_CHANGED)
            {
                MediaFormat newFormat = encoder.getOutputFormat();
                Log.i(TAG, "calling mMediaMuxer.addTrack()");
                if (encoder == mVideoEncoder) {
                    mVideoTrackIndex = mMediaMuxer.addTrack(newFormat);
                } else {
                    mAudioTrackIndex = mMediaMuxer.addTrack(newFormat);
                }
                mTrackCount++;
                if (mTrackCount == expectedTrackCount()) {
                    Log.i(TAG, "calling mMediaMuxer.start()");
                    mMediaMuxer.start();
                    mMuxerStarted = true;
                    processQueues();
                }
            }
            else if (encoderStatus < 0)
            {
                // Ignore unexpected status.
                Log.e(TAG, "encoderStatus < 0");
            } 
            else 
            {
                ByteBuffer encodedData = encoder.getOutputBuffer(encoderStatus);
                if (encodedData == null) {
                    throw new RuntimeException("encoderOutputBuffer " + encoderStatus + " was null");
                }

                if ((bufferInfo.flags & MediaCodec.BUFFER_FLAG_CODEC_CONFIG) != 0) {
                    // Ignore codec config data.
                    bufferInfo.size = 0;
                }

                if (bufferInfo.size != 0) {
                    if (mMuxerStarted) {
                        int track = encoder == mVideoEncoder ? mVideoTrackIndex : mAudioTrackIndex;
                        mMediaMuxer.writeSampleData(track, encodedData, bufferInfo);
                    } else {
                        // Only the samples waiting for the second track need a
                        // copy. The codec reuses its buffer after release.
                        ByteBuffer copy = ByteBuffer.allocateDirect(bufferInfo.size);
                        encodedData.position(bufferInfo.offset);
                        encodedData.limit(bufferInfo.offset + bufferInfo.size);
                        copy.put(encodedData);
                        MediaCodec.BufferInfo info = new MediaCodec.BufferInfo();
                        info.set(0, bufferInfo.size, bufferInfo.presentationTimeUs, bufferInfo.flags);
                        Queue<EncodedData> queue = encoder == mVideoEncoder ? videoQueue : audioQueue;
                        queue.add(new EncodedData(copy, info));
                    }
                }

                encoder.releaseOutputBuffer(encoderStatus, false);

                if ((bufferInfo.flags & MediaCodec.BUFFER_FLAG_END_OF_STREAM) != 0) {
                    break; // Break out of the loop if EOS is reached.
                }
            }
        }
    }
}
