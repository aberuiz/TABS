# devtools::test() and load_all() attach TABS and export everything, which hides
# code that only works after library(TABS). These tests call TABS:: from a fresh
# R session in which the package is loaded but never attached.

# Library paths in which `TABS` is the code under test. Under R CMD check the
# loaded namespace is already an installed copy. Under load_all() it is the
# source directory, so install that source into a temporary library first.
tabs_test_libpaths <- function() {
  path <- getNamespaceInfo("TABS", "path")
  if (file.exists(file.path(path, "Meta", "package.rds"))) {
    return(.libPaths())
  }
  lib <- tempfile("TABS-lib-")
  dir.create(lib)
  out <- callr::rcmd(
    "INSTALL",
    c("--no-docs", "--no-multiarch", "--no-test-load", "-l", lib, path),
    fail_on_status = FALSE
  )
  if (out$status != 0) {
    stop("Installing TABS for the unattached tests failed:\n", out$stderr)
  }
  c(lib, .libPaths())
}

test_that("GetProjects and TABSdecoder find the codebook without library(TABS)", {
  skip_if_not_installed("callr")

  result <- callr::r(function() {
    attached_before <- "package:TABS" %in% search()

    decoded <- TABS:::TABSdecoder("Caldwell")

    form <- NULL
    responses <- list(
      list(
        data = list(list(
          ProjectNumber = "TABS2026000001",
          ProjectStatus = 3001L,
          City = 77L,
          County = 2028L,
          TypeOfWork = 9001L
        )),
        recordsFiltered = 1
      ),
      list(data = list(), recordsFiltered = 1)
    )
    page <- 0L
    projects <- testthat::with_mocked_bindings(
      TABS::GetProjects(
        county = "Travis", city = "Austin",
        reg_begin = "11/24/26", reg_end = "12/01/26",
        request_interval = 0
      ),
      perform_tabs_request = function(request, ...) {
        page <<- page + 1L
        if (page == 1L) form <<- request$body$data
        responses[[page]]
      },
      .package = "TABS"
    )

    list(
      attached = attached_before || "package:TABS" %in% search(),
      decoded = decoded,
      county = as.character(form$LocationCounty),
      city = as.character(form$LocationCity),
      projects = projects
    )
  }, libpath = tabs_test_libpaths())

  expect_false(result$attached)
  # The default codebook is unfiltered, so this is the first "Caldwell" entry.
  expect_equal(
    result$decoded,
    TABS::codebook$code[match("Caldwell", TABS::codebook$value)]
  )
  expect_equal(result$county, "2227")
  expect_equal(result$city, "77")
  expect_s3_class(result$projects, "data.frame")
  expect_equal(nrow(result$projects), 1L)
  expect_equal(result$projects$County, "Caldwell")
  expect_equal(result$projects$City, "Austin")
  expect_equal(result$projects$ProjectStatus, "Inspection Complete")
})
