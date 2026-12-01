package com.angie.flutterbluetoothserialplus;

import java.io.IOException;
import java.io.InputStream;
import java.io.OutputStream;
import java.util.UUID;
import java.util.Arrays;

import android.bluetooth.BluetoothAdapter;
import android.bluetooth.BluetoothDevice;
import android.bluetooth.BluetoothSocket;

/// Universal Bluetooth serial connection class (for Java)
public abstract class BluetoothConnection
{
    protected static final UUID DEFAULT_UUID = UUID.fromString("00001101-0000-1000-8000-00805F9B34FB");

    protected BluetoothAdapter bluetoothAdapter;

    protected ConnectionThread connectionThread = null;

    public boolean isConnected() {
        return connectionThread != null && connectionThread.requestedClosing != true;
    }



    public BluetoothConnection(BluetoothAdapter bluetoothAdapter) {
        this.bluetoothAdapter = bluetoothAdapter;
    }



    // @TODO . `connect` could be done perfored on the other thread
    // @TODO . `connect` parameter: timeout
    // @TODO . `connect` other methods than `createRfcommSocketToServiceRecord`, including hidden one raw `createRfcommSocket` (on channel).
    // @TODO ? how about turning it into factoried?
    /// Connects to given device by hardware address
    public void connect(String address, UUID uuid) throws IOException {
        if (isConnected()) {
            throw new IOException("already connected");
        }

        BluetoothDevice device = bluetoothAdapter.getRemoteDevice(address);
        if (device == null) {
            throw new IOException("device not found");
        }

        // HC-05 / cheap SPP modules are finicky: depending on the phone's
        // Bluetooth stack, the *secure* SPP socket, the *insecure* SPP socket,
        // or a raw reflection channel may be the only one that works. Try each
        // in turn and keep the first that connects. Collect every failure so
        // the Dart side can show exactly what the stack reported.
        //
        // A single pass can still fail with "read ret: -1" when the module's
        // one RFCOMM slot was only just released (e.g. a terminal app was
        // connected a moment ago) or when the phone's SDP cache for the device
        // is stale. Both clear within a second, so make up to two passes with a
        // short settle delay between them before giving up.
        StringBuilder log = new StringBuilder();
        BluetoothSocket socket = null;
        final int attempts = 2;

        for (int attempt = 1; attempt <= attempts && socket == null; attempt++) {
            if (attempt > 1) {
                log.append("-- retry ").append(attempt).append(" -- ");
                try { Thread.sleep(1200); } catch (InterruptedException ignored) {}
            }

            // Make sure the radio is out of discovery before we touch a socket.
            bluetoothAdapter.cancelDiscovery();

            socket = tryConnect(device, uuid, log);
        }

        if (socket == null) {
            throw new IOException("All RFCOMM methods failed for " + address
                    + " (name=" + device.getName()
                    + ", bond=" + device.getBondState() + "): " + log.toString()
                    + " -- If this is not your HC-05 (e.g. earbuds/headset), it "
                    + "has no serial port and can never connect. If it IS the "
                    + "HC-05, close any app still connected to it and power-cycle "
                    + "the module, then retry.");
        }

        connectionThread = new ConnectionThread(socket);
        connectionThread.start();
    }

    /// One full pass through every RFCOMM strategy. Returns the first socket
    /// that connects, or null if all fail (appending each failure to {@code log}).
    private BluetoothSocket tryConnect(BluetoothDevice device, UUID uuid,
            StringBuilder log) {
        BluetoothSocket socket = null;

        // 1. Secure RFCOMM to the SPP service record (the standard path — this
        //    is exactly what a serial-terminal app does by default).
        {
            BluetoothSocket s = null;
            try {
                s = device.createRfcommSocketToServiceRecord(uuid);
                s.connect();
                socket = s;
            } catch (Exception e) {
                closeQuietly(s);
                log.append("[secure-uuid] ").append(e.getMessage())
                        .append(" | ");
            }
        }

        // 2. Insecure RFCOMM to the SPP service record. HC-05 modules that skip
        //    authentication usually connect here.
        if (socket == null) {
            BluetoothSocket s = null;
            try {
                s = device.createInsecureRfcommSocketToServiceRecord(uuid);
                s.connect();
                socket = s;
            } catch (Exception e) {
                closeQuietly(s);
                log.append("[insecure-uuid] ").append(e.getMessage())
                        .append(" | ");
            }
        }

        // 3. Hidden createRfcommSocket(channel 1) via reflection.
        if (socket == null) {
            BluetoothSocket s = null;
            try {
                s = (BluetoothSocket) device.getClass()
                        .getMethod("createRfcommSocket", new Class[]{int.class})
                        .invoke(device, Integer.valueOf(1));
                s.connect();
                socket = s;
            } catch (Exception e) {
                closeQuietly(s);
                log.append("[reflect-ch1] ").append(e.getMessage())
                        .append(" | ");
            }
        }

        // 4. Hidden createInsecureRfcommSocket(channel 1) via reflection.
        if (socket == null) {
            BluetoothSocket s = null;
            try {
                s = (BluetoothSocket) device.getClass()
                        .getMethod("createInsecureRfcommSocket",
                                new Class[]{int.class})
                        .invoke(device, Integer.valueOf(1));
                s.connect();
                socket = s;
            } catch (Exception e) {
                closeQuietly(s);
                log.append("[reflect-insecure-ch1] ").append(e.getMessage())
                        .append(" | ");
            }
        }

        return socket;
    }

    /// Closes a socket, ignoring any error. Prevents leaking a half-open
    /// RFCOMM channel (which would hold an HC-05's single connection slot).
    private static void closeQuietly(BluetoothSocket s) {
        if (s != null) {
            try {
                s.close();
            } catch (Exception ignored) {}
        }
    }

    /// Connects to given device by hardware address (default UUID used)
    public void connect(String address) throws IOException {
        connect(address, DEFAULT_UUID);
    }
    
    /// Disconnects current session (ignore if not connected)
    public void disconnect() {
        if (isConnected()) {
            connectionThread.cancel();
            connectionThread = null;
        }
    }

    /// Writes to connected remote device 
    public void write(byte[] data) throws IOException {
        if (!isConnected()) {
            throw new IOException("not connected");
        }

        connectionThread.write(data);
    }

    /// Callback for reading data.
    protected abstract void onRead(byte[] data);

    /// Callback for disconnection.
    protected abstract void onDisconnected(boolean byRemote);

    /// Thread to handle connection I/O
    private class ConnectionThread extends Thread  {
        private final BluetoothSocket socket;
        private final InputStream input;
        private final OutputStream output;
        private boolean requestedClosing = false;
        
        ConnectionThread(BluetoothSocket socket) {
            this.socket = socket;
            InputStream tmpIn = null;
            OutputStream tmpOut = null;

            try {
                tmpIn = socket.getInputStream();
                tmpOut = socket.getOutputStream();
            } catch (IOException e) {
                e.printStackTrace();
            }

            this.input = tmpIn;
            this.output = tmpOut;
        }

        /// Thread main code
        public void run() {
            byte[] buffer = new byte[1024];
            int bytes;

            while (!requestedClosing) {
                try {
                    bytes = input.read(buffer);
                    if (bytes < 0) break;

                    onRead(Arrays.copyOf(buffer, bytes));
                } catch (IOException e) {
                    // `input.read` throws when closed by remote device
                    break;
                }
            }

            // Make sure output stream is closed
            if (output != null) {
                try {
                    output.close();
                }
                catch (Exception e) {}
            }

            // Make sure input stream is closed
            if (input != null) {
                try {
                    input.close();
                }
                catch (Exception e) {}
            }

            // Callback on disconnected, with information which side is closing
            onDisconnected(!requestedClosing);

            // Just prevent unnecessary `cancel`ing
            requestedClosing = true;
        }

        /// Writes to output stream
        public void write(byte[] bytes) throws IOException {
            output.write(bytes);
        }

        /// Stops the thread, disconnects
        public void cancel() {
            if (requestedClosing) {
                return;
            }
            requestedClosing = true;

            // Flush output buffers befoce closing
            try {
                output.flush();
            }
            catch (Exception e) {}

            // Close the connection socket
            if (socket != null) {
                try {
                    // Might be useful (see https://stackoverflow.com/a/22769260/4880243)
                    Thread.sleep(111);

                    socket.close();
                }
                catch (Exception e) {}
            }
        }
    }
}
