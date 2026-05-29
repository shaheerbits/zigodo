// Imports
const std = @import("std");
const Allocator = std.mem.Allocator;
const ArrayList = std.ArrayList;

// Global Constants
const FILE_NAME = "todos.txt";

// Structs
const Todo = struct { title: []const u8, completed: bool };

pub fn main() !void {
    var gpa = std.heap.GeneralPurposeAllocator(.{}){};
    defer _ = gpa.deinit();

    const allocator = gpa.allocator();

    const args = try std.process.argsAlloc(allocator);
    defer std.process.argsFree(allocator, args);

    var todos: ArrayList(Todo) = .empty;
    defer {
        for (todos.items) |todo| {
            allocator.free(todo.title);
        }

        todos.deinit(allocator);
    }

    try loadTodos(&todos, allocator);

    if (args.len < 2) {
        return std.debug.print("Please provide the command you want to execute!\n", .{});
    }

    const command = args[1];

    if (std.mem.eql(u8, command, "help")) {
        printUsage();
    } else if (std.mem.eql(u8, command, "add")) {
        if (args.len < 3) {
            return std.debug.print("Please provide a todo name.\n", .{});
        }

        try addTodo(&todos, allocator, args[2]);
        try saveTodos(todos.items, allocator);
    } else if (std.mem.eql(u8, command, "list")) {
        listTodos(todos.items);
    } else if (std.mem.eql(u8, command, "done")) {
        if (args.len < 3) {
            return std.debug.print("Please provide todo number!\n", .{});
        }

        const index = std.fmt.parseInt(usize, args[2], 10) catch {
            return std.debug.print("Please provide a valid number!\n", .{});
        };

        try markTodoDone(&todos, index);
        try saveTodos(todos.items, allocator);
    } else if (std.mem.eql(u8, command, "delete")) {
        if (args.len < 3) {
            return std.debug.print("Please provide todo number!\n", .{});
        }

        const index = std.fmt.parseInt(usize, args[2], 10) catch {
            return std.debug.print("Please provide a valid number!\n", .{});
        };

        deleteTodo(&todos, allocator, index);
        try saveTodos(todos.items, allocator);
    } else if (std.mem.eql(u8, command, "clear")) {
        clearTodos(&todos, allocator);
        try saveTodos(todos.items, allocator);
    } else if (std.mem.eql(u8, command, "edit")) {
        if (args.len < 4) {
            return std.debug.print("Please provide todo number and new todo!\n", .{});
        }

        const index = std.fmt.parseInt(usize, args[2], 10) catch {
            return std.debug.print("Please provide a valid number!\n", .{});
        };

        try editTodo(&todos, allocator, index, args[3]);
        try saveTodos(todos.items, allocator);
    } else {
        std.debug.print("Unknown command: {s}\n", .{command});
    }
}

fn printUsage() void {
    std.debug.print(
        \\---------------------------------------------------------------
        \\***************************************************************
        \\---------------------------------------------------------------
        \\
        \\ Available Commands:
        \\
        \\      add "todo"                 Add a todo
        \\      list                       Show todos
        \\      done <number>              Mark todo done
        \\      edit <number> "new todo"   Edit todo
        \\      delete <number>            Delete todo
        \\      clear                      Clear all todos
        \\      help                       Show commands
        \\
        \\---------------------------------------------------------------
        \\***************************************************************
        \\---------------------------------------------------------------
    , .{});
}

fn saveTodos(todos: []Todo, allocator: Allocator) !void {
    const file = try std.fs.cwd().createFile(FILE_NAME, .{});
    defer file.close();

    var file_content: ArrayList(u8) = .empty;
    defer file_content.deinit(allocator);

    for (todos) |todo| {
        const symbol = if (todo.completed) "[x]" else "[ ]";
        const todo_info = try std.fmt.allocPrint(allocator, "{s} {s}\n", .{ symbol, todo.title });
        defer allocator.free(todo_info);
        try file_content.appendSlice(allocator, todo_info);
    }

    try file.writeAll(file_content.items);
}

fn loadTodos(todos: *ArrayList(Todo), allocator: Allocator) !void {
    const file = std.fs.cwd().openFile(FILE_NAME, .{}) catch |err| {
        if (err == error.FileNotFound) return;
        return err;
    };
    defer file.close();

    const file_content = try file.readToEndAlloc(allocator, 1024 * 1024);
    defer allocator.free(file_content);

    var iter = std.mem.splitScalar(u8, file_content, '\n');

    while (iter.next()) |todo_info| {
        const is_not_todo = todo_info.len < 4;
        if (is_not_todo) continue;
        const owned_title = try allocator.dupe(u8, todo_info[4..]);
        const completed = std.mem.startsWith(u8, todo_info, "[x] ");
        const todo = Todo{ .title = owned_title, .completed = completed };
        try todos.append(allocator, todo);
    }
}

fn addTodo(todos: *ArrayList(Todo), allocator: Allocator, todo_name: []const u8) !void {
    const owned_title = try allocator.dupe(u8, todo_name);
    const new_todo = Todo{ .title = owned_title, .completed = false };
    try todos.append(allocator, new_todo);
    std.debug.print("Adding todo: {s}\n", .{new_todo.title});
}

fn listTodos(todos: []Todo) void {
    if (todos.len == 0) return std.debug.print("No todos to list.\n", .{});
    for (todos, 1..) |todo, index| {
        std.debug.print("{d}. {s} {s}\n", .{ index, todo.title, if (todo.completed) "[x]" else "[ ]" });
    }
}

fn markTodoDone(todos: *ArrayList(Todo), index: usize) !void {
    if (index == 0 or index > todos.items.len) {
        return std.debug.print("Invalid todo number.\n", .{});
    }

    todos.items[index - 1].completed = true;
    std.debug.print("Marking todo as done: {d}\n", .{index});
}

fn deleteTodo(todos: *ArrayList(Todo), allocator: Allocator, index: usize) void {
    if (index == 0 or index > todos.items.len) {
        return std.debug.print("Invalid todo number.\n", .{});
    }

    allocator.free(todos.items[index - 1].title);

    _ = todos.orderedRemove(index - 1);
    std.debug.print("Deleting todo: {d}\n", .{index});
}

fn clearTodos(todos: *ArrayList(Todo), allocator: Allocator) void {
    if (todos.items.len == 0) {
        return std.debug.print("No items to clear.\n", .{});
    }

    for (todos.items) |todo| {
        allocator.free(todo.title);
    }

    todos.clearRetainingCapacity();
}

fn editTodo(todos: *ArrayList(Todo), allocator: Allocator, index: usize, updated_name: []const u8) !void {
    if (index == 0 or index > todos.items.len) {
        return std.debug.print("Invalid todo number.\n", .{});
    }

    const owned_title = try allocator.dupe(u8, updated_name);

    allocator.free(todos.items[index - 1].title);
    todos.items[index - 1].title = owned_title;

    std.debug.print("Updated todo {d}: {s}\n", .{ index, updated_name });
}
