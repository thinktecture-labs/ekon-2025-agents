# PascalAgent - AI Agent Demo for EKON 2025

This is a FreePascal port of the C# agent demonstration, showcasing core concepts of building AI agents with Large Language Models (LLMs).

## What This Demonstrates

This educational project demonstrates key patterns for building AI agents:

### 1. LLM Integration
- **OpenAI-compatible API communication** - Works with OpenAI, Anthropic (via OpenRouter), Ollama
- **JSON request/response handling** - Using FreePascal's built-in fpjson unit
- **Retry logic with exponential backoff** - Production-grade error handling for API failures

### 2. Tool System
- **Tools extend LLM capabilities** - Read/write files, make web requests, etc.
- **Manual registration** - Simplified approach (vs C#'s reflection-based discovery)
- **User approval for safety** - Interactive approval before executing potentially dangerous operations

### 3. Memory Management
- **Conversation context tracking** - Maintains history of interactions
- **Token-based limits** - Automatic memory compaction when limits are reached
- **State persistence** - Save/load agent state for crash recovery

### 4. Agent Architecture
- **Orchestration** - Coordinates LLM, tools, and memory
- **Multi-step reasoning** - Tool call loops for complex tasks
- **Error handling** - Comprehensive try/except throughout

## Key Differences from C# Version

The C# version (`EkonAgent`) demonstrates more advanced features:

1. **Reflection-based tool discovery** - Automatic via `[Tool]` attributes (limited in Pascal)
2. **Streaming responses** - Real-time display of LLM reasoning (simplified here)
3. **Dependency injection** - ASP.NET Core's DI container (manual wiring here)
4. **Advanced logging** - Microsoft.Extensions.Logging (simplified here)
5. **Async/await throughout** - Full async architecture (limited in Pascal)

This Pascal version focuses on core concepts using only FPC's built-in libraries.

### Important: HTTPS/SSL Support

For HTTPS endpoints (OpenAI, OpenRouter), the code uses FPC's built-in `opensslsockets` unit, which requires system OpenSSL libraries:

- **macOS**: OpenSSL is pre-installed
- **Linux**: Install with `sudo apt-get install libssl-dev`
- **Windows**: Download from https://slproweb.com/products/Win32OpenSSL.html

The `opensslsockets` unit is part of FPC's standard FCL (Free Component Library) - no external packages needed!

## Requirements

- **Free Pascal Compiler (FPC) 3.2.0 or later**
- **Operating System**: Linux, macOS, or Windows
- **System SSL Libraries**: OpenSSL (usually pre-installed on macOS/Linux)
  - macOS: Pre-installed
  - Linux: `apt-get install libssl-dev` or equivalent
  - Windows: Download OpenSSL from slproweb.com
- **LLM Provider**: One of the following:
  - Ollama (local, recommended for testing)
  - OpenAI API key
  - OpenRouter API key

## Installation

### 1. Install Free Pascal

**macOS (via Homebrew):**
```bash
brew install fpc
```

**Ubuntu/Debian:**
```bash
sudo apt-get install fpc
```

**Windows:**
Download installer from https://www.freepascal.org/download.html

### 2. Clone Repository

```bash
git clone <repository-url>
cd PascalAgent
```

### 3. Configure LLM Provider

Edit `appsettings.json` to configure your LLM provider:

**For Ollama (local):**
```json
{
  "Agent": {
    "Models": {
      "Reasoning": "mistral-large:latest",
      "Execution": "mistral-small3.2:24b"
    },
    "API": {
      "BaseUrl": "http://localhost:11434/v1",
      "ApiKey": "none"
    }
  }
}
```

**For OpenAI:**
```json
{
  "Agent": {
    "Models": {
      "Reasoning": "gpt-4",
      "Execution": "gpt-3.5-turbo"
    },
    "API": {
      "BaseUrl": "https://api.openai.com/v1",
      "ApiKey": "YOUR_OPENAI_API_KEY"
    }
  }
}
```

**For OpenRouter:**
```json
{
  "Agent": {
    "Models": {
      "Reasoning": "anthropic/claude-opus-4.1",
      "Execution": "anthropic/claude-sonnet-4"
    },
    "API": {
      "BaseUrl": "https://openrouter.ai/api/v1",
      "ApiKey": "YOUR_OPENROUTER_API_KEY"
    }
  }
}
```

## Building

**Linux/macOS:**
```bash
chmod +x build.sh
./build.sh
```

**Windows:**
```cmd
build.bat
```

The executable will be created in the `bin/` directory.

## Running

### macOS / Linux (Recommended)
```bash
./start.sh appsettings.json
```

The `start.sh` script automatically:
- Detects your Homebrew OpenSSL installation (works on both Intel and Apple Silicon Macs)
- Sets up the library path for HTTPS support
- Handles config file paths (relative or absolute)

For OpenRouter/HTTPS:
```bash
./start.sh appsettings.openrouter.json
```

### Windows
```cmd
cd bin
PascalAgent.exe ..\appsettings.json
```

### Direct Execution (Not Recommended)
If you must run the binary directly without the wrapper:
```bash
cd bin
export DYLD_FALLBACK_LIBRARY_PATH="$(brew --prefix openssl@3)/lib:$DYLD_FALLBACK_LIBRARY_PATH"
./PascalAgent ../appsettings.json
```

## Usage

### Interactive Commands

Once running, you can:

- **Ask questions**: Just type your message and press Enter
- **/help** - Show available commands
- **/config** - Display current configuration
- **/tools** - List loaded tools
- **/reset** - Clear conversation history
- **/save** - Save current state
- **/exit** - Exit the application

### Tool Approval

When the agent wants to use a tool (e.g., read a file), you'll be prompted:

```
=== Tool Approval Required ===
Tool: file_system
Description: Perform file system operations
Parameters: {"operation":"read_file","path":"example.txt"}
==============================
Approve? (y/n):
```

Type `y` to approve or `n` to deny.

## Project Structure

```
PascalAgent/
├── src/
│   ├── Core/
│   │   ├── AgentConfiguration.pas  # Configuration management
│   │   └── Agent.pas                # Main agent orchestration
│   ├── LLM/
│   │   ├── LLMModels.pas            # Data models for LLM API
│   │   └── LLMClient.pas            # HTTP client for LLM communication
│   ├── Tools/
│   │   ├── ToolBase.pas             # Tool interface and base types
│   │   ├── ToolRegistry.pas         # Tool registration and management
│   │   └── FileSystemTool.pas       # File system operations tool
│   └── Memory/
│       └── MemoryManager.pas        # Conversation memory management
├── PascalAgent.lpr                  # Main program entry point
├── appsettings.json                 # Configuration file
├── build.sh                         # Build script (Unix)
├── build.bat                        # Build script (Windows)
└── README.md                        # This file
```

## Example Session

```
> What files are in the current directory?
[Agent] Processing message: What files are in the current directory?...
[Agent] LLM requested 1 tool calls

=== Tool Approval Required ===
Tool: file_system
Description: Perform file system operations
Parameters: {"operation":"list_directory","path":"."}
==============================
Approve? (y/n): y

[Agent] Tool succeeded: Contents of .:
[DIR]  src
[FILE] PascalAgent.lpr (1234 bytes)
[FILE] appsettings.json (567 bytes)
...

Agent> The current directory contains...
```

## Extending the Agent

### Adding New Tools

1. Create a new unit implementing `ITool` interface:

```pascal
unit MyCustomTool;

{$mode objfpc}{$H+}{$J-}

interface

uses ToolBase;

type
  TMyCustomTool = class(TInterfacedObject, ITool)
  public
    function GetName: string;
    function GetDescription: string;
    function GetParametersSchema: string;
    function Execute(const AParameters: string): TToolResult;
  end;

implementation

function TMyCustomTool.GetName: string;
begin
  Result := 'my_custom_tool';
end;

function TMyCustomTool.GetDescription: string;
begin
  Result := 'Description of what my tool does';
end;

function TMyCustomTool.GetParametersSchema: string;
begin
  Result := '{"type":"object","properties":{},"required":[]}';
end;

function TMyCustomTool.Execute(const AParameters: string): TToolResult;
begin
  // Your tool implementation here
  Result := TToolResult.Ok('Success!');
end;

end.
```

2. Register the tool in `PascalAgent.lpr`:

```pascal
procedure RegisterBuiltInTools(ARegistry: TToolRegistry);
var
  MyTool: TMyCustomTool;
  Meta: TToolMetadata;
begin
  MyTool := TMyCustomTool.Create;
  Meta := TToolMetadata.Create;
  Meta.Name := 'my_custom_tool';
  Meta.Description := 'Description of what my tool does';
  Meta.Category := 'Custom';
  Meta.RequiresApproval := True;
  ARegistry.RegisterTool(MyTool, Meta);
end;
```

## Troubleshooting

### "Tool not found" errors

Make sure the tool is registered in `RegisterBuiltInTools()` in `PascalAgent.lpr`.

### HTTP connection failures

- Check that your LLM provider is running (e.g., Ollama)
- Verify the BaseUrl in `appsettings.json`
- Check your API key if using OpenAI/OpenRouter

### Compilation errors

Make sure you have FPC 3.2.0 or later:
```bash
fpc -iV
```

## License

This is an educational demonstration for the EKON 2025 conference.

## Comparison with C# Version

For the full-featured implementation with:
- Streaming responses
- Reflection-based tool discovery
- Advanced error handling
- Comprehensive logging
- Async/await throughout
- Complete test suite

See the C# version in `../EkonAgent/`

## Resources

- **Free Pascal**: https://www.freepascal.org/
- **Ollama**: https://ollama.ai/
- **OpenRouter**: https://openrouter.ai/
- **OpenAI API**: https://platform.openai.com/

## Conference Notes

This project demonstrates that the core concepts of AI agents can be implemented
in any language, not just modern high-level languages. The principles are universal:

1. **Stateless LLMs need context** - Always send conversation history
2. **Tools extend capabilities** - Give LLMs access to external systems
3. **Memory management is crucial** - Stay within token limits
4. **Error handling is essential** - APIs fail, plan for it
5. **State persistence enables recovery** - Save everything, always

While FreePascal lacks some conveniences of modern languages (async/await,
advanced RTTI, etc.), it demonstrates these concepts clearly using only
built-in libraries.
