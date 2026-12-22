// Emissor da prova de telemetria (spec 006, US1, US2 e US4). Escreve logs na saída padrão, para o coletor de
// nó, e envia traces e métricas por OTLP/HTTP em JSON, só com a biblioteca padrão. Não confere nada: quem
// confere é scripts/telemetry-probe.sh, com o mesmo cases.json.
//
//	probe emit             logs, traces e casos de redação da execução RUN_ID
//	probe metric <valor>   métrica payin_alert_test, a cada 15 s, por DURATION
package main

import (
	"bytes"
	"crypto/rand"
	_ "embed"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"os"
	"strconv"
	"time"
)

//go:embed cases.json
var casesJSON []byte

type testCase struct {
	Name  string          `json:"name"`
	Key   string          `json:"key"`
	Value json.RawMessage `json:"value"`
	Text  string          `json:"text"`
}

type obj = map[string]any

const service = "telemetry-probe"

func main() {
	var err error
	switch {
	case len(os.Args) == 2 && os.Args[1] == "emit":
		err = emit()
	case len(os.Args) == 3 && os.Args[1] == "metric":
		err = metric(os.Args[2])
	default:
		err = fmt.Errorf("uso: probe emit | probe metric <valor>")
	}
	if err != nil {
		fmt.Fprintln(os.Stderr, "erro:", err)
		os.Exit(1)
	}
}

func emit() error {
	run, traceID := os.Getenv("RUN_ID"), os.Getenv("TRACE_ID")
	if run == "" || len(traceID) != 32 {
		return fmt.Errorf("RUN_ID e TRACE_ID (32 hexadecimais) são obrigatórios")
	}
	var cases struct{ Sensitive, Harmless []testCase }
	if err := json.Unmarshal(casesJSON, &cases); err != nil {
		return err
	}

	// US1: um trace com erro e um log com o mesmo trace_id.
	root := id(8)
	spans := []obj{span(traceID, root, "prova erro", 50*time.Millisecond, true, nil, nil)}
	logJSON(obj{"level": "error", "msg": "prova-correlacao", "run": run, "trace_id": traceID, "span_id": root})

	// US1-3: 200 traces saudáveis e rápidos; 5 com erro e 5 lentos, que ficam todos.
	for range 200 {
		spans = append(spans, span(id(16), id(8), "prova saudavel", 20*time.Millisecond, false, nil, nil))
	}
	for range 5 {
		spans = append(spans,
			span(id(16), id(8), "prova com erro", 20*time.Millisecond, true, nil, nil),
			span(id(16), id(8), "prova lenta", 1500*time.Millisecond, false, nil, nil))
	}

	// US2: cada caso em texto, em JSON (na raiz e aninhado) e em span (nome, atributo, estado e evento).
	for _, c := range append(cases.Sensitive, cases.Harmless...) {
		fmt.Printf("prova-texto run=%s caso=%s | %s\n", run, c.Name, c.Text)
		list := []any{c.Text, obj{c.Key: c.Value}}
		if c.Key == "obs" { // sem chave que indique o dado, o valor sozinho também tem de ser reconhecido
			list = append(list, c.Value)
		}
		logJSON(obj{"level": "info", "msg": "prova-json " + c.Text, "run": run, "caso": c.Name,
			c.Key: c.Value, "dados": obj{c.Key: c.Value, "lista": list}})
		attrs := []obj{attr("caso", c.Name), rawAttr(c.Key, c.Value), attr("detalhe", c.Text)}
		// Com erro, para a amostragem guardar todos.
		spans = append(spans, span(id(16), id(8), "prova-caso "+c.Text, time.Millisecond, true, attrs, []obj{{
			"name": "evento", "timeUnixNano": nano(time.Now()),
			"attributes": []obj{rawAttr(c.Key, c.Value), attr("detalhe", c.Text)},
		}}))
		spans[len(spans)-1]["status"].(obj)["message"] = c.Text
	}

	if err := post("/v1/traces", obj{"resourceSpans": []obj{{
		"resource":   resource(),
		"scopeSpans": []obj{{"scope": obj{"name": service}, "spans": spans}},
	}}}); err != nil {
		return err
	}
	fmt.Printf("prova-fim run=%s spans=%d\n", run, len(spans))
	return nil
}

func metric(value string) error {
	v, err := strconv.ParseFloat(value, 64)
	if err != nil {
		return err
	}
	d, err := time.ParseDuration(os.Getenv("DURATION"))
	if err != nil {
		return fmt.Errorf("DURATION: %w", err)
	}
	for end := time.Now().Add(d); ; time.Sleep(15 * time.Second) {
		if err := post("/v1/metrics", obj{"resourceMetrics": []obj{{
			"resource": resource(),
			"scopeMetrics": []obj{{"scope": obj{"name": service}, "metrics": []obj{{
				"name":  "payin_alert_test",
				"gauge": obj{"dataPoints": []obj{{"timeUnixNano": nano(time.Now()), "asDouble": v}}},
			}}}},
		}}}); err != nil {
			return err
		}
		if time.Now().Add(15 * time.Second).After(end) {
			return nil
		}
	}
}

func span(trace, spanID, name string, d time.Duration, failed bool, attrs, events []obj) obj {
	end := time.Now()
	status := obj{"code": 1}
	if failed {
		status = obj{"code": 2}
	}
	return obj{"traceId": trace, "spanId": spanID, "name": name, "kind": 2, "status": status,
		"startTimeUnixNano": nano(end.Add(-d)), "endTimeUnixNano": nano(end),
		"attributes": attrs, "events": events}
}

func resource() obj { return obj{"attributes": []obj{attr("service.name", service)}} }

func attr(k, v string) obj { return obj{"key": k, "value": obj{"stringValue": v}} }

// rawAttr mantém o tipo do caso: número vai como intValue.
func rawAttr(k string, raw json.RawMessage) obj {
	var s string
	if json.Unmarshal(raw, &s) == nil {
		return attr(k, s)
	}
	return obj{"key": k, "value": obj{"intValue": string(raw)}}
}

func id(n int) string {
	b := make([]byte, n)
	rand.Read(b)
	return hex.EncodeToString(b)
}

func nano(t time.Time) string { return strconv.FormatInt(t.UnixNano(), 10) }

func logJSON(o obj) {
	b, _ := json.Marshal(o)
	fmt.Println(string(b))
}

func post(path string, body obj) error {
	b, err := json.Marshal(body)
	if err != nil {
		return err
	}
	c := http.Client{Timeout: 10 * time.Second}
	res, err := c.Post(os.Getenv("OTLP_ENDPOINT")+path, "application/json", bytes.NewReader(b))
	if err != nil {
		return err
	}
	defer res.Body.Close()
	out, _ := io.ReadAll(res.Body)
	if res.StatusCode != http.StatusOK {
		return fmt.Errorf("%s: HTTP %d: %s", path, res.StatusCode, out)
	}
	// Rejeição parcial também vem com 200.
	if bytes.Contains(out, []byte("rejected")) {
		return fmt.Errorf("%s: rejeição parcial: %s", path, out)
	}
	return nil
}
