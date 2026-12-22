// Prova ponta a ponta dos dados de um ambiente (spec 005, research R9; contrato em contracts/cli.md).
// Roda como Job no namespace do ambiente, com as credenciais entregues pelo External Secrets.
// Uma linha ✔/✘ por passo; sai com código 1 no primeiro passo que falhar.
package main

import (
	"bytes"
	"context"
	"crypto/rand"
	"crypto/tls"
	"crypto/x509"
	"encoding/binary"
	"encoding/hex"
	"encoding/json"
	"fmt"
	"io"
	"net/http"
	"net/url"
	"os"
	"strings"
	"time"

	"github.com/hamba/avro/v2"
	"github.com/jackc/pgx/v5"
	"github.com/twmb/franz-go/pkg/kgo"
	"github.com/twmb/franz-go/pkg/sasl/scram"
	"github.com/valkey-io/valkey-go"
)

const (
	group    = "payin.platform"
	topic    = "payin.platform.probe.v1"
	artifact = topic + "-value"
	schemaV1 = `{"type":"record","name":"Probe","namespace":"payin.platform","fields":[` +
		`{"name":"id","type":"string"},{"name":"at","type":"long"}]}`
	// Campo obrigatório novo, sem default: quebra BACKWARD.
	schemaBad = `{"type":"record","name":"Probe","namespace":"payin.platform","fields":[` +
		`{"name":"id","type":"string"},{"name":"at","type":"long"},{"name":"extra","type":"string"}]}`
)

type probe struct {
	ID string `avro:"id"`
	At int64  `avro:"at"`
}

var (
	ctx      = context.Background()
	registry = env("REGISTRY_URL")
	hc       *http.Client
	token    string
)

func env(k string) string {
	v := os.Getenv(k)
	if v == "" {
		fail("configuração", fmt.Errorf("variável %s ausente", k))
	}
	return v
}

func ok(format string, a ...any) { fmt.Printf("✔ "+format+"\n", a...) }

func fail(step string, err error) {
	fmt.Printf("✘ %s: %v\n", step, err)
	os.Exit(1)
}

func main() {
	pool := x509.NewCertPool()
	ca, err := os.ReadFile(env("CA_FILE"))
	if err != nil || !pool.AppendCertsFromPEM(ca) {
		fail("CA local", fmt.Errorf("não li %s", os.Getenv("CA_FILE")))
	}
	hc = &http.Client{Timeout: 20 * time.Second, Transport: &http.Transport{TLSClientConfig: &tls.Config{RootCAs: pool}}}

	token, err = clientToken()
	if err != nil {
		fail("token da conta de serviço", err)
	}

	globalID := registerSchema()
	checkRule()
	refuseIncompatible()
	kafkaRoundTrip(globalID)
	database()
	cache()
}

// --- registry

func clientToken() (string, error) {
	form := url.Values{"grant_type": {"client_credentials"}, "client_id": {env("CLIENT_ID")}, "client_secret": {env("CLIENT_SECRET")}}
	resp, err := hc.PostForm(env("TOKEN_URL"), form)
	if err != nil {
		return "", err
	}
	defer resp.Body.Close()
	var t struct {
		AccessToken string `json:"access_token"`
	}
	if resp.StatusCode != 200 {
		return "", fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	if err := json.NewDecoder(resp.Body).Decode(&t); err != nil {
		return "", err
	}
	return t.AccessToken, nil
}

func call(method, path string, body any, out any) (int, error) {
	var r io.Reader
	if body != nil {
		b, _ := json.Marshal(body)
		r = bytes.NewReader(b)
	}
	req, _ := http.NewRequestWithContext(ctx, method, registry+path, r)
	req.Header.Set("Content-Type", "application/json")
	req.Header.Set("Authorization", "Bearer "+token)
	resp, err := hc.Do(req)
	if err != nil {
		return 0, err
	}
	defer resp.Body.Close()
	if out != nil && resp.StatusCode < 300 {
		return resp.StatusCode, json.NewDecoder(resp.Body).Decode(out)
	}
	io.Copy(io.Discard, resp.Body)
	return resp.StatusCode, nil
}

func content(schema string) map[string]any {
	return map[string]any{"content": map[string]any{"content": schema, "contentType": "application/json"}}
}

func registerSchema() int64 {
	var res struct {
		Version struct {
			GlobalID int64  `json:"globalId"`
			Version  string `json:"version"`
		} `json:"version"`
	}
	body := map[string]any{"artifactId": artifact, "artifactType": "AVRO", "firstVersion": content(schemaV1)}
	code, err := call("POST", "/groups/"+group+"/artifacts?ifExists=FIND_OR_CREATE_VERSION", body, &res)
	if err != nil || code != 200 {
		fail("registro do schema", fmt.Errorf("HTTP %d %v", code, err))
	}
	ok("schema %s registrado (globalId %d, versão %s)", artifact, res.Version.GlobalID, res.Version.Version)
	return res.Version.GlobalID
}

func checkRule() {
	var rule struct {
		Config string `json:"config"`
	}
	code, err := call("GET", "/admin/rules/COMPATIBILITY", nil, &rule)
	if err != nil || code != 200 || rule.Config != "BACKWARD" {
		fail("regra global", fmt.Errorf("HTTP %d config=%q %v", code, rule.Config, err))
	}
	ok("regra global BACKWARD ativa")
}

func refuseIncompatible() {
	code, err := call("POST", "/groups/"+group+"/artifacts/"+artifact+"/versions?dryRun=true", content(schemaBad), nil)
	if err != nil || (code != 409 && code != 400 && code != 422) {
		fail("versão incompatível", fmt.Errorf("esperava recusa, veio HTTP %d %v", code, err))
	}
	ok("versão incompatível recusada (HTTP %d)", code)
}

func schemaByGlobalID(id int64) (avro.Schema, error) {
	req, _ := http.NewRequestWithContext(ctx, "GET", fmt.Sprintf("%s/ids/globalIds/%d", registry, id), nil)
	resp, err := hc.Do(req)
	if err != nil {
		return nil, err
	}
	defer resp.Body.Close()
	b, _ := io.ReadAll(resp.Body)
	if resp.StatusCode != 200 {
		return nil, fmt.Errorf("HTTP %d", resp.StatusCode)
	}
	return avro.Parse(string(b))
}

// --- Kafka: formato do Apicurio, byte mágico 0 + globalId (8 bytes) + Avro binário.

func kafkaRoundTrip(globalID int64) {
	sch, err := schemaByGlobalID(globalID)
	if err != nil {
		fail("schema pelo globalId", err)
	}
	b := make([]byte, 8)
	rand.Read(b)
	sent := probe{ID: hex.EncodeToString(b), At: time.Now().UnixMilli()}
	payload, err := avro.Marshal(sch, sent)
	if err != nil {
		fail("serialização Avro", err)
	}
	msg := make([]byte, 9, 9+len(payload))
	binary.BigEndian.PutUint64(msg[1:], uint64(globalID))
	msg = append(msg, payload...)

	auth := scram.Auth{User: env("KAFKA_USER"), Pass: env("KAFKA_PASSWORD")}.AsSha512Mechanism()
	cl, err := kgo.NewClient(kgo.SeedBrokers(env("KAFKA_BOOTSTRAP")), kgo.SASL(auth), kgo.RequiredAcks(kgo.AllISRAcks()))
	if err != nil {
		fail("cliente Kafka", err)
	}
	defer cl.Close()
	tctx, cancel := context.WithTimeout(ctx, 30*time.Second)
	defer cancel()
	rec := &kgo.Record{Topic: topic, Key: []byte(sent.ID), Value: msg}
	if err := cl.ProduceSync(tctx, rec).FirstErr(); err != nil {
		fail("produção", err)
	}

	cons, err := kgo.NewClient(kgo.SeedBrokers(env("KAFKA_BOOTSTRAP")), kgo.SASL(auth),
		kgo.ConsumePartitions(map[string]map[int32]kgo.Offset{topic: {rec.Partition: kgo.NewOffset().At(rec.Offset)}}))
	if err != nil {
		fail("consumidor Kafka", err)
	}
	defer cons.Close()
	fetches := cons.PollRecords(tctx, 1)
	if errs := fetches.Errors(); len(errs) > 0 {
		fail("consumo", errs[0].Err)
	}
	recs := fetches.Records()
	if len(recs) != 1 || len(recs[0].Value) < 9 || recs[0].Value[0] != 0 {
		fail("consumo", fmt.Errorf("mensagem ausente ou fora do formato"))
	}
	gotID := int64(binary.BigEndian.Uint64(recs[0].Value[1:9]))
	rsch, err := schemaByGlobalID(gotID)
	if err != nil {
		fail("schema do consumidor", err)
	}
	var got probe
	if err := avro.Unmarshal(rsch, recs[0].Value[9:], &got); err != nil {
		fail("desserialização Avro", err)
	}
	if got != sent {
		fail("comparação", fmt.Errorf("enviado %+v, recebido %+v", sent, got))
	}
	ok("mensagem Avro produzida e consumida (igual; partição %d, offset %d)", rec.Partition, rec.Offset)
}

// --- PostgreSQL pelo pooler; a role não entra em outro banco.

func database() {
	dsn := func(db string) string {
		u := url.URL{Scheme: "postgres", User: url.UserPassword(env("DB_USER"), env("DB_PASSWORD")),
			Host: env("DB_HOST") + ":5432", Path: db, RawQuery: "sslmode=require&connect_timeout=10"}
		return u.String()
	}
	conn, err := pgx.Connect(ctx, dsn(env("DB_NAME")))
	if err != nil {
		fail("banco pelo pooler", err)
	}
	var one int
	err = conn.QueryRow(ctx, "select 1").Scan(&one)
	conn.Close(ctx)
	if err != nil || one != 1 {
		fail("banco pelo pooler", err)
	}
	ok("banco %s pelo pooler", env("DB_NAME"))

	if c, err := pgx.Connect(ctx, dsn(env("DB_FORBIDDEN"))); err == nil {
		c.Close(ctx)
		fail("isolamento do banco", fmt.Errorf("%s entrou em %s", env("DB_USER"), env("DB_FORBIDDEN")))
	} else if !strings.Contains(err.Error(), "permission denied") {
		fail("isolamento do banco", err)
	}
	ok("role %s recusada no banco %s", env("DB_USER"), env("DB_FORBIDDEN"))
}

// --- Valkey

func cache() {
	c, err := valkey.NewClient(valkey.ClientOption{InitAddress: []string{env("VALKEY_ADDR")},
		Username: "default", Password: env("VALKEY_PASSWORD"), DisableCache: true})
	if err != nil {
		fail("valkey", err)
	}
	defer c.Close()
	if err := c.Do(ctx, c.B().Ping().Build()).Error(); err != nil {
		fail("valkey PING", err)
	}
	key := "probe:" + time.Now().Format(time.RFC3339Nano)
	if err := c.Do(ctx, c.B().Set().Key(key).Value("ok").ExSeconds(60).Build()).Error(); err != nil {
		fail("valkey SET", err)
	}
	v, err := c.Do(ctx, c.B().Get().Key(key).Build()).ToString()
	if err != nil || v != "ok" {
		fail("valkey GET", err)
	}
	ok("valkey PING/SET/GET")
}
