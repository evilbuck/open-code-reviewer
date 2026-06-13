# Code Review Tool

## Purpose

This tool will review code on github based on triggers.
It uses custom Harnesses and github sdk and api calls to facilitate this.

## Technology

Ruby on Rails, ruby_llm, ActiveJob, SolidQueue

## AI / LLM

**Models**
gpt-5.4, kimi-k2.7, minimax-m3, qwen-3.6-pro, qwen-3.7-max, opus-4.8, GLM-5.1

## Documentation

Keep user documentation up-to-date in docs/
Update and revise as you build the code. This can be your North star.
Use diagrams, example code, and sectioned formatting to convey decisions and architecture.

Documentation should happen during the planning and building steps. Anytime the implementation changes, the docs should too. 

### Agent Docs
This is specifically for agent use. Be concise, be short, be efficient. Agents are good at parsing docs like this. docs/agents/
