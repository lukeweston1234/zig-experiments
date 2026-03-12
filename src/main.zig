const std = @import("std");

const RingError = error{
    BufferFull,
};

const Ringbuff = struct {
    data: []f32,
    writeIdx: usize,
    readIdx: usize,
    mask: usize,

    fn new(size: usize, allocator: std.mem.Allocator) !Ringbuff {
        std.debug.assert(std.math.isPowerOfTwo(size));
        const data = try allocator.alloc(f32, size);
        return Ringbuff{ .data = data, .writeIdx = 0, .readIdx = 0, .mask = size - 1 };
    }

    fn deinit(self: *Ringbuff, allocator: std.mem.Allocator) void {
        allocator.free(self.data);
    }

    inline fn insert(self: *Ringbuff, item: f32) !void {
        const nextIdx = (self.writeIdx + 1) & self.mask;
        if (nextIdx == self.readIdx) {
            return error.BufferFull;
        }
        self.data[self.writeIdx] = item;
        self.writeIdx = nextIdx;
    }

    inline fn pop(self: *Ringbuff) ?f32 {
        if (self.readIdx == self.writeIdx) return null;
        const item = self.data[self.readIdx];
        self.readIdx = (self.readIdx + 1) & self.mask;
        return item;
    }
};

test "basic wrap around and capacity" {
    const allocator = std.testing.allocator;
    var rb = try Ringbuff.new(4, allocator);
    defer rb.deinit(allocator);

    // Fill buffer
    try rb.insert(10.0);
    try rb.insert(20.0);
    try rb.insert(30.0);

    // Another item should fail
    try std.testing.expectError(error.BufferFull, rb.insert(40.0));

    try std.testing.expectEqual(@as(?f32, 10.0), rb.pop());
    try std.testing.expectEqual(@as(?f32, 20.0), rb.pop());

    // Test Wrap-around
    try rb.insert(40.0);
    try rb.insert(50.0);

    try std.testing.expectEqual(@as(?f32, 30.0), rb.pop());
    try std.testing.expectEqual(@as(?f32, 40.0), rb.pop());
    try std.testing.expectEqual(@as(?f32, 50.0), rb.pop());

    try std.testing.expectEqual(@as(?f32, null), rb.pop());
}

test "fill and empty" {
    const allocator = std.testing.allocator;
    var rb = try Ringbuff.new(2, allocator);
    defer rb.deinit(allocator);

    try rb.insert(1.1);
    try std.testing.expectError(error.BufferFull, rb.insert(2.2));

    _ = rb.pop();
    try std.testing.expect(rb.pop() == null);
}

test "large buffer wrap and drain" {
    const allocator = std.testing.allocator;
    const size = 1024;
    var rb = try Ringbuff.new(size, allocator);
    defer rb.deinit(allocator);

    // Fill the buffer
    var i: usize = 0;
    while (i < size - 1) : (i += 1) {
        try rb.insert(@floatFromInt(i));
    }

    // Should fail as it is full
    try std.testing.expectError(error.BufferFull, rb.insert(9999.0));

    // Drain half the buffer
    var count: usize = 0;
    while (count < 512) : (count += 1) {
        const val = rb.pop() orelse return error.TestUnexpectedNull;
        try std.testing.expectEqual(@as(f32, @floatFromInt(count)), val);
    }

    // Fill it back up
    i = 0;
    while (i < 512) : (i += 1) {
        try rb.insert(@floatFromInt(i + 1000));
    }

    // Drain it again from max capacity, drain count should be size - 1
    var drained_count: usize = 0;
    while (rb.pop()) |_| {
        drained_count += 1;
    }

    try std.testing.expectEqual(@as(usize, 1023), drained_count);

    try std.testing.expectEqual(@as(?f32, null), rb.pop());
}
