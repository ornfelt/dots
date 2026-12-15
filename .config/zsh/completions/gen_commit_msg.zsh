# gen_commit_msg.py ({code_root_dir}/dev/x/utils/ai/git_commit_msg), .gen_commit_msg: a commit
# message for the staged diff from an AI provider.
#
#   gen_commit_msg.sh -p <Tab>      the providers

_gen_commit_msg() {
    _arguments \
        '(--staged)--cached[the staged changes (the default)]' \
        '(--cached)--staged[the same, as git diff --staged]' \
        '--repo=[the repository (default the cwd)]:repo:_files -/' \
        '(-p --provider)'{-p+,--provider=}'[the AI provider]:provider:((openai\:"chatgpt, gpt" claude\:anthropic googleai\:"gemini, google" llamacpp\:"a llama.cpp server" ollama\:"an Ollama server"))' \
        '(-m --model)'{-m+,--model=}'[the model]:model:' \
        '--large-model=[the model for big diffs]:model:' \
        '--force-large-model[always the large model]' \
        '--temperature=[the sampling temperature]:temperature:(0 0.2 0.7)' \
        '--max-tokens=[the token budget of the answer]:tokens:(4096 8192 16384)' \
        '--ollama-url=[the Ollama server]:url:_urls' \
        '--llamacpp-url=[the llama.cpp server]:url:_urls' \
        '--large-model-lines=[the large model above this many diff lines]:lines:(1000)' \
        '--confirm-lines=[ask above this many diff lines]:lines:(3000)' \
        '--shorten-lines=[shorten the diff above this many lines]:lines:(5000)' \
        '--max-lines=[shorten to this many lines]:lines:(3000)' \
        '(-y --yes)'{-y,--yes}'[do not ask about a big diff]' \
        '--raw[print the message only, no colors]' \
        '--no-copy[do not copy the message]' \
        '--keep-diff[keep the diff file]' \
        '--dump[write the request and the answer to files]' \
        '--dump-dir=[the dir of those files]:dir:_files -/' \
        '--dry-run[build the prompt, ask no provider]' \
        '--no-style-context[do not send the recent commit subjects]' \
        '--no-color[no ANSI colors]' \
        '(-v --verbose)'{-v,--verbose}'[log the provider calls]' \
        '(- *)--list-providers[print the providers, models and keys found]' \
        '(- *)'{-h,--help}'[print the help]'
}

custom_completion_script _gen_commit_msg my_scripts/2025/gen_commit_msg.sh git_commit_msg/gen_commit_msg.py
