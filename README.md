# Changes

1. Created Julia environment and added .gitignore file to ignore Julia artifacts and VSCode settings. A Julia environment file (Project.toml) is included to manage dependencies, this will ensure your results can be reproduced by others. 
2. Moved code to `main.jl` rather than a Jupyter notebook. This will make it easier (in the long run) to share code and results with others, and to run the code in a more standard way.
3. Simplified the `dataframe_to_dict` function
4. Changed the data `dict`s to `DefaultDict`s to avoid need to use the `get` function to access values.
5. Changed all the data from `parameters` to just being the dictionary values. Having these are parameters isn't bad, but it makes debugging more difficult. In general (for Julia) `Parameter`s are for values in the model that get updated between simulations. If these aren't changing, then it's more memory efficient to just have them as values in the dictionary.
6. Some of the data were singletons (e.g. `bopdef`, `c0`, `g0`, `i0`), so I moved those to the top of the data loading section and left the rest as they were. This could have been the cause of the issue in the original code.
7. Cleaned up the model making it easier to read and debug. 

I learned something from your code! The `@input` macro has the syntax

```julia
@input(price, quantity, nest, taxes=[...])
```

I did not realize the keywords could appear anywhere in the argument list:

```julia
@input(price, quantity, taxes=[...], nest)
```

