# <Project name> design principles

How the interface should look, read and respond. For a project with no screens, this covers its API, command line or config: naming, output and error messages. Zeview's reviewer checks every reviewed PR against this file, so keep it under a page and write rules a reviewer can test a change against.

## Must

Breaking one of these is a critical finding.

- <Every action works with the keyboard alone and at phone width>

## Prefer

Going against one of these is a warning.

- <Reuse the components in `src/ui/` before writing a new one>
- <Error messages say what happened and what to do next>

## Look at these first

- <`src/ui/Button.tsx`: the reference for size, colour and states>
