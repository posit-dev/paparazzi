inner_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::textInput(ns("name"), "Name", "inner initial"),
    shiny::actionButton(ns("bump"), "Bump"),
    shiny::textOutput(ns("greeting"))
  )
}

inner_server <- function(id) {
  shiny::moduleServer(id, function(input, output, session) {
    clicks <- shiny::reactiveVal(0L)
    shiny::observeEvent(input$bump, clicks(clicks() + 1L))
    output$greeting <- shiny::renderText(paste("Hello", input$name))
    session$exportTestValues(clicks = clicks())
  })
}

outer_ui <- function(id) {
  ns <- shiny::NS(id)
  shiny::tagList(
    shiny::h3("Outer"),
    inner_ui(ns("inner"))
  )
}

outer_server <- function(id) {
  shiny::moduleServer(id, function(input, output, session) {
    inner_server("inner")
  })
}

ui <- shiny::fluidPage(
  shiny::textInput("title", "Title", "initial"),
  shiny::actionButton("call_provider", "Call provider"),
  shiny::actionButton("register_late", "Register late"),
  shiny::actionButton("close_session", "Close session"),
  shiny::textOutput("title_out"),
  shiny::textOutput("failing"),
  outer_ui("outer")
)

server <- function(input, output, session) {
  provider_calls <- shiny::reactiveVal(0L)
  shiny::observeEvent(input$call_provider, {
    provider_calls(provider_calls() + 1L)
  })

  shiny::observeEvent(input$close_session, session$close())

  # An export that the app registers only after the session is running.
  shiny::observeEvent(input$register_late, {
    session$exportTestValues(late_value = "late")
  })

  output$title_out <- shiny::renderText(input$title)
  output$failing <- shiny::renderText(stop("boom"))

  session$exportTestValues(
    provider_calls = provider_calls(),
    nothing = NULL,
    integer_value = 3L,
    double_value = 3,
    factor_value = factor(c("a", "b", "a"), levels = c("b", "a")),
    frame_value = data.frame(x = 1:2, y = c("u", "v")),
    list_value = list(a = 1L, b = list(c = "d")),
    title_length = nchar(input$title)
  )

  outer_server("outer")
}

on_start <- function() {
  cat("PAPARAZZI_TEST_MODE:", shiny::getShinyOption("testmode"), "\n")
}

shiny::shinyApp(ui, server, onStart = on_start)
