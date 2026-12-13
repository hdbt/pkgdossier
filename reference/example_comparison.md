# A stored comparison of the bundled package

The comparison that `compare_runs(example_dossier())` returns after
[`prepare_versions()`](https://hdbt.github.io/pkgdossier/reference/prepare_versions.md)
and
[`run_scenarios()`](https://hdbt.github.io/pkgdossier/reference/run_scenarios.md),
made when this version of pkgdossier was built and stored in the package
with the plots it compares. Reading it installs and runs nothing, so it
is what the help pages' examples and the vignette use to show
[`differences()`](https://hdbt.github.io/pkgdossier/reference/differences.md),
[`summary()`](https://rdrr.io/r/base/summary.html),
[`write_dossier_html()`](https://hdbt.github.io/pkgdossier/reference/write_dossier_html.md)
and the other functions that read a comparison. Its timings, provenance
and dates are those of the machine it was made on. `$dossier` is
[`example_dossier()`](https://hdbt.github.io/pkgdossier/reference/example_dossier.md):
running the stages on it makes a fresh comparison.

## Usage

``` r
example_comparison()
```

## Value

An object of class `pkgdossier_comparison`, as
[`compare_runs()`](https://hdbt.github.io/pkgdossier/reference/compare_runs.md)
returns.

## Examples

``` r
cmp <- example_comparison()
cmp
#> <pkgdossier comparison> udfixture 1.0.0 -> 1.1.0
#> 3 scenario(s), 28 step(s) compared, 2 not run; abba runs, 3 timed repeats per timed step
#> Verdict: 4 severe changes (field_removed, error_new, argument_new_required, argument_removed); 19 other differences; 1 unstable step; 1 scenario problem.
#> 
#> Differences by kind (severity):
#>   unstable                  0     1 in 1 step(s)
#>   error_new                 1     1 in 1 step(s)
#>   field_removed             1     1 in 1 step(s)
#>   argument_removed          1     1 in 1 step(s)
#>   argument_new_required     1     1 in 1 step(s)
#>   condition_class_changed   2     2 in 2 step(s)
#>   value_moved               2     4 in 4 step(s), 3 distinct
#>   warning_new               2     1 in 1 step(s)
#>   default_changed           2     1 in 1 step(s)
#>   output_changed            3     3 in 3 step(s)
#>   plot_changed              3     1 in 1 step(s)
#>   slower                    3     1 in 1 step(s)
#>   faster                    3     1 in 1 step(s)
#>   warning_gone              4     1 in 1 step(s)
#>   field_added               4     1 in 1 step(s)
#>   error_fixed               4     1 in 1 step(s)
#>   argument_added            4     1 in 1 step(s)
#>   export_added              4     1 in 1 step(s)
#> 
#> NEWS candidates (3 bullet(s) in NEWS.md after 1.0.0): 18 of 24 difference(s) in steps no NEWS bullet names.
#> 
#> 2 difference(s) in udfixture's own DESCRIPTION fields (Version, Packaged, ...), as an example printing sessionInfo() shows them, are not listed.
#> 
#> Coverage: the scenarios use 17 of 18 exported functions. Not used: new_helper.
#> 
#> Scenario problems (error under both versions): api/err_class
#> 
#> Most severe (severity 0-2), identical changes once:
#>   unstable                 api/noisy : differs between runs -> differs between runs  [no NEWS]
#>   field_removed            api/result res$b  [no NEWS]
#>   error_new                api/check error: - -> `x` must be character
#>   argument_new_required    (namespace)/extend_result keep: - -> (required)  [no NEWS]
#>   argument_removed         (namespace)/warn_gone verbose: TRUE -> -  [no NEWS]
#>   value_moved              est$main (2 steps): 0.5 -> 0.6
#>   value_moved              ex_estimate/ex-02 (value): 0.5 -> 0.6
#>   warning_new              api/warn_new warning: - -> results may be unstable  [no NEWS]
#>   condition_class_changed  api/warn_class warning: simpleWarning/warning/condition -> slowWarning/warning/condition  [no NEWS]
#>   condition_class_changed  api/err_class error: simpleError/error/condition -> inputError/error/condition  [no NEWS]
#>   value_moved              api/label lab: alpha -> beta  [no NEWS]
#>   default_changed          (namespace)/report digits: 2 -> 3  [no NEWS]
head(differences(cmp)[, c("step", "kind", "path")])
#>            step                  kind     path
#> 1         noisy              unstable     <NA>
#> 2        result         field_removed    res$b
#> 3         check             error_new    error
#> 4 extend_result argument_new_required     keep
#> 5     warn_gone      argument_removed  verbose
#> 6      estimate           value_moved est$main
```
